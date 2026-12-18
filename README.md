<div align="center">

# DockDesk Suite

**私有 NAS / Linux 宿主机的一体化移动端桌面与媒体追踪套件**

*DockDesk Flutter 客户端 · Dockge 定制服务端 · 巡影 Mediary Scout 多元数据版 · 官方 PanSou*

<p>
  <a href="https://github.com/QFgood/dead/releases"><img src="https://img.shields.io/github/v/release/QFgood/dead?label=DockDesk%20APK&color=2563EB&style=flat-square" alt="Release"></a>
  <img src="https://img.shields.io/badge/Flutter-3.50.1-02569B?logo=flutter&logoColor=white&style=flat-square" alt="Flutter 3.50.1">
  <img src="https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white&style=flat-square" alt="Docker Compose">
  <img src="https://img.shields.io/badge/Android%20%7C%20iOS-120Hz%20Liquid%20Glass-0EA5E9?style=flat-square" alt="120Hz Liquid Glass">
  <a href="THIRD_PARTY_NOTICES.md"><img src="https://img.shields.io/badge/Licenses-GPLv3%20%2F%20MIT%20%2F%200BSD-10B981?style=flat-square" alt="Licenses"></a>
</p>

<p>
  <a href="#-项目组成">项目组成</a> ·
  <a href="#-整体架构">整体架构</a> ·
  <a href="#-一键自部署">一键自部署</a> ·
  <a href="#-下载移动端-apk">下载 APK</a> ·
  <a href="#-本地开发与-ci">本地开发与 CI</a> ·
  <a href="THIRD_PARTY_NOTICES.md">开源许可与致谢</a>
</p>

</div>

---

## ✨ 项目组成

本仓库采用 **Polyglot Monorepo（多语言单仓）** 架构，将移动端客户端与自托管服务端统一管理，便于跨端联调与一键部署；资源检索服务 **PanSou** 保持零侵入，在编排中直接引用官方版本。

| 模块 | 目录 | 技术栈 | 核心能力 | 许可协议 |
| --- | --- | --- | --- | --- |
| **DockDesk 移动端** | [`apps/mobile`](apps/mobile) | Flutter 3.50.1 · Riverpod · `prism_ui` | 120Hz 液态玻璃浮动底栏、浅色/纯黑 OLED 双主题与 5 套强调色、Linux Bento 监控曲线、巡影全原生面板、影视推荐滑动卡片、统一通知中心、NAS 中转更新 | [GPLv3](apps/mobile/LICENSE) |
| **Dockge 定制服务端** | [`apps/dockge`](apps/dockge) | Node.js · TypeScript · Vue | 基于 [`louislam/dockge`](https://github.com/louislam/dockge) 扩展移动端 REST API、宿主机实时监控、局域网免密登录、内置 SSE/ntfy 推送通道、GitHub Releases APK 更新中转 | [MIT](apps/dockge/LICENSE) |
| **巡影 Scout 服务端** | [`apps/scout`](apps/scout) | Next.js · TypeScript · PostgreSQL | 基于 [`fancydirty/mediary-scout`](https://github.com/fancydirty/mediary-scout) 打造 TMDB/AniList 双元数据、待播新番预约、每日 04:00 推荐缓存预热、OMDb 烂番茄评分、网盘媒体库恢复、按服务 SOCKS5 代理与多 API 连通性检测 | [0BSD](apps/scout/LICENSE) |
| **PanSou（官方版）** | [`deploy`](deploy/docker-compose.yml) | Official Image / `#main` | **不合入本仓源码**，通过 Docker Compose 直接运行官方 `ghcr.io/fish2018/pansou-web:latest`（可选从官方 `main` 源码构建） | 官方上游协议 |

---

## 🧭 整体架构

```text
  📱 DockDesk App (Android / iOS · Flutter 3.50.1 · 120Hz 液态玻璃底栏)
        │
        ├──▶ 宿主机状态 / Stack 管理 / 推送订阅 / APK 更新中转
        │         └──▶ 🐳 dockge (:5001)  ──▶ Docker Engine & /opt/stacks
        │
        └──▶ 搜索 / 推荐卡片 / 媒体库 / 追剧表 / 预约 / API 连通性检测
                  └──▶ 🎬 scout-web (:3004)
                            ├──▶ 🐘 postgres (持久化媒体库、任务与每日推荐缓存)
                            ├──▶ 🔎 pansou (官方镜像 · 内网 http://pansou)
                            └──▶ 🌐 TMDB / AniList / OMDb / 字幕 / 网盘 / LLM
```

---

## 🚀 一键自部署

主机需安装 Git、Docker Engine 与 Docker Compose v2：

```bash
git clone https://github.com/QFgood/dead.git dockdesk-suite
cd dockdesk-suite/deploy
cp .env.example .env
# 按需修改 .env 中的端口、镜像源前缀（DOCKER_MIRROR）与已有卷路径
GIT_SHA="$(git rev-parse HEAD)" docker compose up -d --build
```

启动完成后访问：

- **Dockge 面板**：`http://<主机IP>:5001`
- **巡影 Scout 面板**：`http://<主机IP>:3004`
- **PanSou**：容器内网自动联动（`http://pansou`），开箱即用

> 如需从 PanSou 官方 GitHub `main` 分支实时源码构建，可在 [`deploy/docker-compose.yml`](deploy/docker-compose.yml) 中注释 `image:` 并取消 `build: https://github.com/fish2018/pansou.git#main` 的注释。

---

## 📱 下载移动端 APK

前往 **[GitHub Releases](https://github.com/QFgood/dead/releases)** 下载与版本标签对应的正式版 APK：

- **主流 Android 手机（推荐）**：`DockDesk-v*-arm64-v8a.apk`
- **不确定设备架构**：`DockDesk-v*-universal.apk`
- **完整性校验**：下载同 Release 下的 `SHA256SUMS.txt` 后执行 `sha256sum -c SHA256SUMS.txt`

安装后可在手机端 **「设置 → 检查更新」** 直接在线升级（优先经已连接的 Dockge NAS 中转下载，中转不可用时自动回退 GitHub 直连）。

---

## 🛠️ 本地开发与 CI

仓库已配置**按目录路径隔离**的 GitHub Actions 工作流，修改单个模块不会触发其他模块的构建：

- [`mobile-ci.yml`](.github/workflows/mobile-ci.yml) & [`release-apk.yml`](.github/workflows/release-apk.yml)：监听 `apps/mobile/**` 与 `v*` 发版标签（Flutter `3.50.1` + Java 21）
- [`dockge-ci.yml`](.github/workflows/dockge-ci.yml)：监听 `apps/dockge/**`（TypeScript 类型检查、测试与前端构建）
- [`scout-ci.yml`](.github/workflows/scout-ci.yml)：监听 `apps/scout/**`（PostgreSQL 集成测试、Lint 与 Typecheck）

各子项目的详细开发文档与部署细节见：

- 移动端文档：[`apps/mobile/README.md`](apps/mobile/README.md)
- Dockge 文档：[`apps/dockge/README.md`](apps/dockge/README.md)
- 巡影 Scout 文档：[`apps/scout/README.md`](apps/scout/README.md)

---

## 📜 开源许可与致谢

各子目录均完整保留上游原始 `LICENSE` 与版权声明，并与各上游官方项目无隶属关系。完整清单与出处见 **[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)**。

### 在手机上更新服务端

首次启用时，请在 Ubuntu 上已有的 QFgood/dead 主分支工作区执行以下命令，沿用原有 Compose 项目名和 deploy/.env。无需重新创建数据库。

```sh
git pull --ff-only origin main
cd deploy
docker compose up -d --no-deps --build dockge
```

使用主账号登录 DockDesk，在「设置 → 关于与更新 → 服务端更新」检查本地 HEAD 与 GitHub main。点击「一键检查并自动更新」会直接执行更新，无需再次确认。系统按 Git 变更路径选择巡影和 Dockge，并比较官方 PanSou 镜像与运行容器的镜像 ID。执行顺序为巡影、PanSou、Dockge。旧版节点可先展开「手动单独更新」更新 Dockge。Dockge 替换期间连接会短暂中断，App 会自动重连。

默认编排将仓库以可写方式挂载至容器的 `/dockdesk-suite`，由 `DOCKDESK_SUITE_DIR` 指定。请使用可信的干净工作区和 HTTPS 远端，确保 Docker Socket、仓库及数据目录可访问。自定义编排须保留相同挂载和 Compose 项目名。远端版本优先通过 Git 查询，GitHub API 用于补充提交摘要。可在 deploy/.env 设置 `DOCKGE_OUTBOUND_PROXY` 与 `DOCKDESK_GITHUB_TOKEN`。请仅在可信网络开放管理接口，非可信局域网应关闭免密登录。
