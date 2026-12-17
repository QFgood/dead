# Third-Party Notices & Upstream Attribution

本仓库为多项目合仓（Monorepo），各子模块均完整保留其上游开源许可证与原作者版权声明，并与各上游官方项目无隶属关系：

| 子目录 | 类型 | 上游项目 | 开源协议 | 说明 |
| --- | --- | --- | --- | --- |
| `apps/mobile` | 独立客户端 | UI 依赖 [chen08209/prism_ui](https://github.com/chen08209/prism_ui) | [GNU GPLv3](apps/mobile/LICENSE) | DockDesk 原生 Flutter 客户端（Android 包名 `com.qfgood.dockdesk`） |
| `apps/dockge` | Unofficial Fork | [louislam/dockge](https://github.com/louislam/dockge) | [MIT License](apps/dockge/LICENSE) | 保留 `Copyright (c) 2023 Louis Lam`；扩展移动端 API、主机监控、内置推送与 APK 更新中转 |
| `apps/scout` | Unofficial Fork | [fancydirty/mediary-scout](https://github.com/fancydirty/mediary-scout) | [0BSD License](apps/scout/LICENSE) | 聚焦 TMDB / AniList 双元数据、动漫追更、网盘恢复、服务代理与推荐发现 |
| `deploy`（PanSou） | 运行时引用官方版 | [fish2018/pansou](https://github.com/fish2018/pansou) | 官方上游协议 | 不合入源码，仅在 `deploy/docker-compose.yml` 中引用官方镜像 / 官方 `main` |
