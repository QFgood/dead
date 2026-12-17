# DockDesk Suite（合仓）

<p>
  <a href="https://github.com/QFgood/dead/releases"><img src="https://img.shields.io/github/v/release/QFgood/dead?label=Mobile%20APK&color=2563EB" alt="Release"></a>
  <a href="THIRD_PARTY_NOTICES.md"><img src="https://img.shields.io/badge/Notices-Third%20Party-green" alt="Third-Party Notices"></a>
  <img src="https://img.shields.io/badge/Flutter-3.50.1-02569B?logo=flutter&logoColor=white" alt="Flutter 3.50.1">
  <img src="https://img.shields.io/badge/Deploy-Docker%20Compose-2496ED?logo=docker&logoColor=white" alt="Docker Compose">
</p>

本仓库将 **DockDesk 移动端 App**、**Dockge 定制服务端** 与 **巡影（Mediary Scout 多元数据版）** 合并为统一的多语言单仓（Monorepo），便于跨端联调与一体化自部署；**PanSou** 保持零侵入，直接通过 Docker Compose 引用官方版本。

## 仓库结构

```text
.
├── apps/
│   ├── mobile/          # DockDesk Flutter 原生移动端（Android / iOS，GPLv3）
│   ├── dockge/          # dockge-o0521（基于 louislam/dockge 的非官方修改版，MIT）
│   └── scout/           # 巡影 Mediary Scout 多元数据版（基于 fancydirty/mediary-scout，0BSD）
├── deploy/
│   ├── docker-compose.yml   # 一键拉起 Dockge + 巡影 + PostgreSQL + 官方 PanSou
│   └── .env.example         # 统一环境变量模板
├── .github/workflows/       # 路径隔离 CI 与 Android APK 自动发版
└── THIRD_PARTY_NOTICES.md   # 上游版权与开源协议汇总
```

## 快速开始

### 1. 服务端一键部署（Docker Compose）

```bash
git clone https://github.com/QFgood/dead.git dockdesk-suite
cd dockdesk-suite/deploy
cp .env.example .env
GIT_SHA="$(git rev-parse HEAD)" docker compose up -d --build
```

默认服务入口：
- **Dockge**：`http://<主机IP>:5001`
- **巡影（Scout）**：`http://<主机IP>:3004`
- **PanSou**：容器内网自动运行官方版（`http://pansou`），无需手动配置

### 2. 下载 Android 客户端（DockDesk）

前往 [GitHub Releases](https://github.com/QFgood/dead/releases) 下载最新正式版 APK（主流机型选 `arm64-v8a.apk`，不确定架构选 `universal.apk`），安装后可在宿主「设置 → 检查更新」通过 NAS 中转或 GitHub 直连无缝覆盖更新。

### 3. 子项目详细文档

- 移动端 DockDesk：[apps/mobile/README.md](apps/mobile/README.md)
- 服务端 Dockge：[apps/dockge/README.md](apps/dockge/README.md)
- 服务端 巡影 Scout：[apps/scout/README.md](apps/scout/README.md)

## 开源许可与致谢

各子项目均完整保留其各自目录中的 `LICENSE` 与上游版权声明，汇总见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
