import { execFile } from "node:child_process";
import { existsSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { get } from "node:https";
import { hostname } from "node:os";
import path from "node:path";
import { promisify } from "node:util";
import { outboundHttpsAgent, outboundProxyURL } from "./outbound-proxy";

type Target = "scout" | "dockge" | "pansou";
type Result = { target: Target; ok: boolean; message: string; time: number };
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
    const result = await exec(binary, git ? [ "-c", "safe.directory=" + cwd, ...args ] : args, {
        cwd, timeout: git ? 90000 : 1800000, maxBuffer: 32 * 1024 * 1024,
        env: { ...process.env, ...(process.env.DOCKDESK_SUITE_PROJECT ? { COMPOSE_PROJECT_NAME: process.env.DOCKDESK_SUITE_PROJECT } : {}), GIT_TERMINAL_PROMPT: "0", ...(sha ? { GIT_SHA: sha } : {}) },
    });
    return result.stdout.trim();
}

function github(): Promise<Latest> {
    return new Promise((resolve, reject) => {
        const token = process.env.DOCKDESK_GITHUB_TOKEN || process.env.GITHUB_TOKEN;
        get("https://api.github.com/repos/QFgood/dead/commits/main", {
            agent: outboundHttpsAgent(outboundProxyURL()), signal: AbortSignal.timeout(8000),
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
        return { busy: !!runningTarget, runningTarget, lastResult };
    }

    private async revision(dir: string) {
        const [ currentSha, currentTime ] = (await this.command(dir, "git", [ "log", "-1", "--format=%H %cI" ])).split(" ");
        return { currentSha, currentTime };
    }

    async status(localOnly = false) {
        const dir = this.directory();
        const local = dir ? await this.revision(dir).catch(() => null) : null;
        if (local && !localOnly && !this.state().busy) {
            this.latest = await this.remote().catch(() => undefined);
        }
        const latestSha = this.latest?.sha ?? null;
        return { configured: !!local, currentSha: local?.currentSha ?? null, currentTime: local?.currentTime ?? null,
            latestSha, latestMessage: this.latest?.message ?? null,
            hasUpdate: !!local && !!latestSha && latestSha !== local.currentSha, ...this.state() };
    }

    async update(target: unknown) {
        if (target !== "scout" && target !== "dockge" && target !== "pansou") {
            throw new SuiteError(400, "无效的更新目标");
        }
        if (this.state().busy) {
            throw new SuiteError(409, "已有更新正在执行");
        }
        const dir = this.directory();
        if (!dir) {
            throw new SuiteError(503, "未配置合仓目录");
        }
        this.running = target;
        let stage = "检查合仓目录";
        try {
            await this.revision(dir);
            const docker = (...args: string[]) => this.command(dir, "docker", [ ...compose, ...args ]);
            if (target === "pansou") {
                stage = "拉取 PanSou 镜像";
                await docker("pull", "pansou");
                stage = "启动 PanSou";
                await docker("up", "-d", "--no-deps", "pansou");
            } else {
                stage = "校验 main 分支与 Git 来源";
                const branch = await this.command(dir, "git", [ "branch", "--show-current" ]);
                const origin = await this.command(dir, "git", [ "remote", "get-url", "origin" ]);
                if (branch !== "main" || !/^(https:\/\/github\.com\/|git@github\.com:)QFgood\/dead(\.git)?$/i.test(origin)) {
                    throw new Error();
                }
                stage = "快进拉取 main";
                await this.command(dir, "git", [ "pull", "--ff-only", "origin", "main" ]);
                const { currentSha } = await this.revision(dir);
                if (target === "scout") {
                    stage = "构建并启动巡影";
                    await this.command(dir, "docker", [ ...compose, "up", "-d", "--no-deps", "--build", "scout-web" ], currentSha);
                } else {
                    stage = "构建 Dockge";
                    await docker("build", "dockge");
                    stage = "启动 Dockge 替换任务";
                    // Reuse the running image and daemon mounts, independent of the container being replaced.
                    const self = hostname();
                    const [ info ] = JSON.parse(await this.command(dir, "docker", [ "inspect", self ]));
                    const host = info.Mounts.find((m: { Destination: string }) => m.Destination === dir)?.Source;
                    const project = info.Config.Labels["com.docker.compose.project"];
                    if (!host || !project) {
                        throw new Error();
                    }
                    this.record({ target, ok: false, message: "restarting", time: Date.now() });
                    await this.command(dir, "docker", [ "run", "--rm", "-d", "--volumes-from", self,
                        ...(host === dir ? [] : [ "-v", host + ":" + host ]),
                        "-w", host, "-e", "COMPOSE_PROJECT_NAME=" + project, "--entrypoint", "node",
                        info.Image, "/app/backend/suite-restart.mjs", this.file ]);
                    return { accepted: true, restarting: true };
                }
            }
            this.record({ target, ok: true, message: "更新完成", time: Date.now() });
        } catch {
            this.record({ target, ok: false, message: stage + "失败", time: Date.now() });
            throw new SuiteError(502, stage + "失败");
        } finally {
            this.running = null;
        }
        return this.status(true);
    }
}
