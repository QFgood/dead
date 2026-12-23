import { execFile } from "node:child_process";
import { existsSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { get } from "node:https";
import { hostname } from "node:os";
import path from "node:path";
import { promisify } from "node:util";
import { outboundHttpsAgent, outboundProxyURL } from "./outbound-proxy";

type Component = "scout" | "dockge" | "pansou";
type Target = Component | "auto";
type Result = { target: Target; targets?: Component[]; pending?: Component[]; ok: boolean; message: string; time: number };
type Latest = { sha: string; message: string };
const compose = [ "compose", "-f", "deploy/docker-compose.yml" ];
const exec = promisify(execFile);

export class SuiteError extends Error {
    constructor(public status: number, message: string) {
        super(message);
    }
}

function suiteDir() {
    const explicit = process.env.DOCKDESK_SUITE_DIR;
    return (explicit ? [ explicit ] : [ "/dockdesk-suite", "/opt/dockdesk-suite", process.cwd(), "../.." ])
        .map(dir => path.resolve(dir)).find(dir => existsSync(path.join(dir, ".git")) &&
            existsSync(path.join(dir, compose[2])));
}

async function run(cwd: string, binary: string, args: string[], sha?: string) {
    const git = binary === "git";
    // Git's repository-specific http.proxy still takes precedence over HTTPS_PROXY.
    const network = git && [ "ls-remote", "fetch", "pull" ].includes(args[0]);
    const proxy = network ? outboundProxyURL()?.href : undefined;
    const result = await exec(binary, git ? [ "-c", "safe.directory=" + cwd, ...args ] : args, {
        cwd, timeout: args[0] === "ls-remote" ? 8500 : git ? 90000 : 1800000, maxBuffer: 32 * 1024 * 1024,
        env: { ...process.env, ...(proxy ? { https_proxy: proxy, HTTPS_PROXY: proxy } : {}), ...(process.env.DOCKDESK_SUITE_PROJECT ? { COMPOSE_PROJECT_NAME: process.env.DOCKDESK_SUITE_PROJECT } : {}), ...(binary === "docker" ? { DOCKER_BUILDKIT: "1" } : {}), GIT_TERMINAL_PROMPT: "0", ...(sha ? { GIT_SHA: sha } : {}) },
    });
    return result.stdout.trim();
}

function github(): Promise<Latest> {
    return new Promise((resolve, reject) => {
        const token = process.env.DOCKDESK_GITHUB_TOKEN || process.env.GITHUB_TOKEN;
        get("https://api.github.com/repos/o0521z/dead/commits/main", {
            agent: outboundHttpsAgent(outboundProxyURL()), signal: AbortSignal.timeout(3000),
            headers: { "User-Agent": "DockDesk", ...(token ? { Authorization: "Bearer " + token } : {}) },
        }, res => {
            if (res.statusCode !== 200) {
                res.resume();
                return reject(new Error("GitHub HTTP " + res.statusCode));
            }
            let body = "";
            res.setEncoding("utf8").on("data", chunk => {
                body += chunk;
                if (body.length > 8000000) {
                    res.destroy(new Error("Response too large"));
                }
            }).on("error", reject).on("end", () => {
                try {
                    const { sha, commit } = JSON.parse(body);
                    if (!/^[a-f0-9]{40}$/.test(sha)) {
                        throw new Error();
                    }
                    resolve({ sha, message: commit.message.split("\n")[0].slice(0, 240) });
                } catch (error) {
                    reject(error);
                }
            });
        }).on("error", reject);
    });
}

export class SuiteUpdate {
    private running: Target | null = null;
    private phase: string | null = null;
    private file: string;
    private latest?: Latest;
    constructor(dataDir: string, private directory = suiteDir, private command = run, private remote = github) {
        this.file = path.resolve(dataDir, "suite-update.json");
    }

    private record(result: Result) {
        writeFileSync(this.file + ".tmp", JSON.stringify(result));
        renameSync(this.file + ".tmp", this.file);
    }

    private state() {
        let lastResult: Result | null = null;
        if (existsSync(this.file)) {
            lastResult = JSON.parse(readFileSync(this.file, "utf8"));
        }
        const restarting = lastResult?.message === "restarting" && Date.now() - lastResult.time < 300000;
        const runningTarget = this.running ?? (restarting ? "dockge" : null);
        return { busy: !!runningTarget, runningTarget, phase: restarting ? "restarting" : this.phase, lastResult };
    }

    private async revision(dir: string) {
        const [ currentSha, currentTime ] = (await this.command(dir, "git", [ "log", "-1", "--format=%H %cI" ])).split(" ");
        return { currentSha, currentTime };
    }

    async status(localOnly = false) {
        const dir = this.directory();
        const local = dir ? await this.revision(dir).catch(() => null) : null;
        if (dir && local && !localOnly && !this.state().busy) {
            const refs = await this.command(dir, "git", [ "ls-remote", "origin", "refs/heads/main" ]).catch(() => "");
            const sha = /^([a-f0-9]{40})\s+refs\/heads\/main$/m.exec(refs)?.[1];
            if (!sha || this.latest?.sha !== sha || !this.latest.message) {
                const summary = await this.remote().catch(() => undefined);
                this.latest = sha ? { sha, message: summary?.sha === sha ? summary.message : "" } : summary;
            }
        }
        const latestSha = this.latest?.sha ?? null;
        return { configured: !!local, currentSha: local?.currentSha ?? null, currentTime: local?.currentTime ?? null,
            latestSha, latestMessage: this.latest?.message || null, supportsAuto: true,
            hasUpdate: !!local && !!latestSha && latestSha !== local.currentSha, ...this.state() };
    }

    private async restart(dir: string) {
        // Reuse the running image and daemon mounts, independent of the container being replaced.
        const self = hostname();
        const [ info ] = JSON.parse(await this.command(dir, "docker", [ "inspect", self ]));
        const host = info.Mounts.find((m: { Destination: string }) => m.Destination === dir)?.Source;
        const project = info.Config.Labels["com.docker.compose.project"];
        if (!host || !project) {
            throw new Error();
        }
        await this.command(dir, "docker", [ "run", "--rm", "-d", "--volumes-from", self,
            ...(host === dir ? [] : [ "-v", host + ":" + host ]),
            "-w", host, "-e", "COMPOSE_PROJECT_NAME=" + project, "--entrypoint", "node",
            info.Image, "/app/backend/suite-restart.mjs", this.file ]);
    }

    async update(target: unknown) {
        if (target !== "auto" && target !== "scout" && target !== "dockge" && target !== "pansou") {
            throw new SuiteError(400, "无效的更新目标");
        }
        const state = this.state();
        if (state.busy) {
            throw new SuiteError(409, "已有更新正在执行");
        }
        const dir = this.directory();
        if (!dir) {
            throw new SuiteError(503, "未配置合仓目录");
        }
        this.running = target;
        this.phase = "checking";
        const auto = target === "auto";
        const targets: Component[] = [];
        // HEAD advances before the builds. Remember outstanding builds even after a failure or restart.
        const pending = new Set(state.lastResult?.pending);
        const save = (message: string, ok = false) =>
            this.record({ target, targets, pending: [...pending], ok, message, time: Date.now() });
        const git = (...args: string[]) => this.command(dir, "git", args);
        const docker = (...args: string[]) => this.command(dir, "docker", args);
        const service = (...args: string[]) => docker(...compose, ...args);
        let stage = "检查合仓目录";
        try {
            let { currentSha } = await this.revision(dir);
            if (target !== "pansou") {
                stage = "校验 main 分支与 Git 来源";
                const branch = await git("branch", "--show-current");
                const origin = await git("remote", "get-url", "origin");
                if (branch !== "main" || !/^(https:\/\/github\.com\/|git@github\.com:)(o0521z|QFgood)\/dead(\.git)?$/i.test(origin)) {
                    throw new Error();
                }
                stage = "获取远端版本";
                await git("fetch", "origin", "main");
                const latest = await git("rev-parse", "origin/main");
                if (latest !== currentSha) {
                    const changes = async (range: string) => {
                        const files = (await git("diff", "--name-only", range, "--no-renames", "-z")).split("\0");
                        if (files.some(file => file.startsWith("apps/scout/"))) pending.add("scout");
                        if (files.some(file => /^(apps\/dockge|deploy)\//.test(file))) pending.add("dockge");
                    };
                    await changes("HEAD..origin/main");
                    stage = "快进拉取 main";
                    const before = currentSha;
                    await git("pull", "--ff-only", "origin", "main");
                    ({ currentSha } = await this.revision(dir));
                    // A second push can arrive between fetch and pull.
                    if (latest !== currentSha) await changes(before + "..HEAD");
                    save("已同步代码，等待构建");
                }
                this.latest = { sha: currentSha, message: await git("log", "-1", "--format=%s") };
            }
            let pansou = target === "pansou";
            if (auto || pansou) {
                stage = "拉取 PanSou 镜像";
                await service("pull", "pansou");
                if (auto) {
                    stage = "比对 PanSou 镜像";
                    const image = await service("config", "--images", "pansou");
                    const next = await docker("image", "inspect", "--format", "{{.Id}}", image);
                    const id = await service("ps", "-q", "pansou");
                    const current = id && await docker("inspect", "--format", "{{.Image}}", id);
                    pansou = !current || current !== next;
                }
            }
            if (target === "scout" || (auto && pending.has("scout"))) {
                this.phase = "scout";
                stage = "构建并启动巡影";
                await this.command(dir, "docker", [ ...compose, "up", "-d", "--no-deps", "--build", "scout-web" ], currentSha);
                targets.push("scout");
                pending.delete("scout");
                save("巡影更新完成", true);
            }
            if (pansou) {
                this.phase = "pansou";
                stage = "启动 PanSou";
                await service("up", "-d", "--no-deps", "pansou");
                targets.push("pansou");
            }
            if (target === "dockge" || (auto && pending.has("dockge"))) {
                this.phase = "dockge";
                stage = "构建 Dockge";
                await service("build", "dockge");
                stage = "启动 Dockge 替换任务";
                save("restarting");
                await this.restart(dir);
                return { accepted: true, restarting: true, ...(auto ? { targets: [ ...targets, "dockge" ] } : {}) };
            }
            const updated = targets.length > 0;
            const message = updated ? "更新完成" : "服务端已是最新版本，无需更新";
            save(message, true);
            return { ...await this.status(true), busy: false, runningTarget: null, phase: null, updated, targets, message };
        } catch (error) {
            const detail = error && typeof error === "object" && "stderr" in error && typeof error.stderr === "string" && error.stderr.trim()
                ? error.stderr.trim().slice(-600)
                : error instanceof Error ? error.message : String(error);
            console.error("[suite-update]", stage, detail);
            save(stage + "失败");
            throw new SuiteError(502, stage + "失败");
        } finally {
            this.running = null;
            this.phase = null;
        }
    }
}
