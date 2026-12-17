import { spawnSync } from "node:child_process";
import { renameSync, writeFileSync } from "node:fs";
import { setTimeout } from "node:timers/promises";

// Allow the old HTTP server to flush the acceptance response first.
await setTimeout(2500);
const file = process.argv[2];
const { status } = spawnSync("docker", [
    "compose", "-f", "deploy/docker-compose.yml", "up", "-d", "--no-deps", "--no-build", "dockge",
], { timeout: 240000, stdio: "inherit" });
const ok = status === 0;
writeFileSync(file + ".tmp", JSON.stringify({
    target: "dockge", time: Date.now(), ok, message: ok ? "Dockge 更新完成" : "Dockge 替换失败",
}));
renameSync(file + ".tmp", file);
process.exitCode = ok ? 0 : 1;
