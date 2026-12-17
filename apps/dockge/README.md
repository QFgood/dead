# dockge-o0521（非官方个人修改版 / Unofficial Fork）

> **声明 / Notice**
>
> 本仓库是基于上游开源项目 **[louislam/dockge](https://github.com/louislam/dockge)** 的**非官方个人修改版（Unofficial Fork）**，用于在自托管 Docker Compose 管理的基础上，为移动端客户端 **[DockDesk](https://github.com/QFgood/dead)** 提供配套后端能力。本项目与官方 Dockge 项目及作者无任何隶属关系。
>
> This repository is an **unofficial personal fork** of **[louislam/dockge](https://github.com/louislam/dockge)** with companion APIs for [DockDesk](https://github.com/QFgood/dead). It is not an official Dockge release.
>
> - **上游原项目 / Upstream**: https://github.com/louislam/dockge
> - **开源许可 / License**: 完整保留上游的 [MIT License](LICENSE)（`Copyright (c) 2023 Louis Lam`）。

## 相对上游的核心扩展

在完整保留原版 Dockge 的 `compose.yaml` 可视化编排、实时日志、Web 终端与多 Agent 管理能力的基础上，本修改版新增了以下面向私有 NAS 与移动端的能力：

| 模块 | 说明 |
| --- | --- |
| **DockDesk 移动端 REST API** | 提供轻量化的移动端 Stack 查询与控制接口，降低移动端长连接与轮询开销。 |
| **Linux 宿主机实时监控** | 新增 `/api/system/stats`，实时上报 CPU 使用率、核心数、系统负载、内存占用与运行时长。 |
| **局域网免密快速登录** | 支持在受信任局域网环境下按需开启免密/简化认证，同时完整保留常规账号密码与 TOTP 登录。 |
| **内置通知中心与推送通道** | 提供统一通知历史与内置 SSE / ntfy 兼容推送接口（`/ntfy/:topics/sse`、`POST /ntfy/:topic`），支持接收巡影等服务推送并直达手机端。 |
| **APK 应用更新中转** | 内置 GitHub Releases 更新检查与 APK 代理中转（支持出站代理配置），让局域网内的 DockDesk 客户端优先通过 NAS 高速拉取更新。 |

## 快速部署（Docker Compose）

在目标 Linux 主机上拉取本仓库并构建启动：

```bash
git clone https://github.com/QFgood/dockge-o0521.git
cd dockge-o0521
docker compose up -d --build
```

默认监听端口 `5001`（`http://<主机IP>:5001`），可通过 `compose.yaml` 按需映射端口与 `/opt/stacks` 目录。

## 开源许可与致谢

- 沿用上游 [MIT License](LICENSE)，完整保留原作者 Louis Lam 的版权声明。
- 如需原版官方镜像与文档，请前往上游项目 [louislam/dockge](https://github.com/louislam/dockge)。
