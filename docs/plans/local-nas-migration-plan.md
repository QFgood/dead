# 零刻 ME Pro 本地化改造设计方案（DockDesk Suite · 零网盘会员版）

> 适用硬件：零刻 ME Pro（PVE 宿主机）
> 目标：将巡影（Scout）从依赖付费网盘（115 / 夸克会员）升级为 **全本地硬盘存储 + BT/磁力主力 + 免费网盘 aria2 兜底**，直喂飞牛影视硬解播放。

---

## 一、物理机与虚拟机拓扑

```mermaid
flowchart TB
    subgraph PVE["零刻 ME Pro (PVE 宿主机)"]
        subgraph VM_DEB["VM1: Debian (开发 & 代理网关)"]
            T3["T3 Code 服务端 + 开发环境"]
            MIHOMO["mihomo (TUN 模式)<br/>对外暴露 socks5h://DEBIAN_IP:7890"]
        end

        subgraph VM_FNOS["VM2: 飞牛 fnOS (核显直通 + NAS + Docker)"]
            FN_TV["飞牛影视 (核显硬解)<br/>监听 /vol1/.../media"]
            subgraph DOCKER["DockDesk Suite Docker Stack"]
                DOCKGE["Dockge (:5001)"]
                SCOUT["巡影 Scout (:3004)"]
                PG["PostgreSQL 16"]
                PANSOU["PanSou (官方镜像零侵入)"]
                PROWLARR["Prowlarr (官方镜像 · BT 聚合搜索)"]
                QB["qBittorrent Enhanced Edition<br/>(主力 BT/磁力 · 内置反吸血)"]
                ARIA2["aria2 (兜底直链下载)"]
                OPENLIST["OpenList (挂载免费天翼/移动网盘转直链)"]
            end
            VOL[("单一存储卷 /vol1/.../dockdesk-media<br/>├── downloads/ (qb + aria2 落盘)<br/>└── media/ (Movies / TV / Anime)")]
        end
    end

    PROWLARR -.->|"SOCKS5 代理"| MIHOMO
    SCOUT -.->|"TMDB / PanSou / Prowlarr 走代理<br/>AniList 直连防429"| MIHOMO
    QB -->|"直连宽带 (不走代理)"| VOL
    ARIA2 -->|"直连宽带"| VOL
    SCOUT -->|"同卷秒级移动整理并删种"| VOL
    VOL --> FN_TV
```

### 网络分流原则（零流量浪费）
| 服务 / 流量 | 出口方式 | 原因 |
| :--- | :--- | :--- |
| **qBittorrent（BT/磁力下载）** | 飞牛直连宽带 | 满速下载，绝不消耗机场流量 |
| **aria2（网盘直链下载）** | 飞牛直连宽带 | 国内网盘 CDN 直连最快 |
| **AniList 元数据** | 飞牛直连宽带 | 避免共享机场 IP 触发 30次/分 429 限流 |
| **TMDB / Prowlarr（海外BT站/蜜柑/Nyaa）** | Debian `socks5h://DEBIAN_IP:7890` | 稳定访问且防 DNS 污染 |
| **Dockge / GitHub 拉取更新** | Debian `socks5h://DEBIAN_IP:7890` | 保证手机一键更新和镜像拉取通畅 |

---

## 二、存储与单卷挂载规范（最关键避坑点）

> [!IMPORTANT]
> **必须单卷挂载！** 飞牛 OS 中 `downloads` 和 `media` 必须位于同一存储空间（如 `/vol1`），且 Docker Compose 中 **统一挂载同一个父目录**（例如 `/vol1/1000/dockdesk-media:/data`）进 `scout-web`、`qbittorrent`、`aria2`。切勿拆成两个 `-v` 卷，否则容器内跨挂载点移动/硬链接会报 `EXDEV` 退化成慢速拷贝。

目录结构规划：
```text
/vol1/1000/dockdesk-media/          # 容器内统一映射为 /data
├── downloads/
│   ├── qb/                         # qBittorrent 下载目录（按分类区分 movies/tv/anime）
│   └── aria2/                      # aria2 兜底下载目录
└── media/                          # 飞牛影视媒体库根目录（自动监听增量刮削）
    ├── Movies/
    │   └── 片名 (2026) {tmdb-12345}/
    │       └── 片名 (2026).mkv
    ├── TV/
    │   └── 剧名 (2025) {tmdb-67890}/
    │       └── Season 01/
    │           └── 剧名 - S01E01.mkv
    └── Anime/
        └── 番名 (2027) {anilist-204363}/
            └── Season 01/
                └── 番名 - S01E01.mkv
```

---

## 三、双通道零会员获取策略（BT 主力 + 免费网盘 aria2 兜底）

### 通道 1：BT / 磁力主力（覆盖 ~85%~90% 资源）
- **搜索源（双源零侵入）**：
  - **Prowlarr（官方镜像）**：聚合动漫源（蜜柑计划 Mikan、Nyaa、动漫花园）与公开影视 BT 站；增删站点直接在 Prowlarr Web 界面勾选，无需改代码。
  - **PanSou（官方镜像 `ghcr.io/fish2018/pansou-web:latest`，零侵入）**：补充磁力结果并提供兜底网盘链接。
- **执行流程**：
  1. 巡影先走现有「**0 缺集门禁 + 未上映门禁 + 2 次熔断**」，确定真实缺失集/已上映电影；
  2. LLM 优选最合适的磁力/种子（中字、高画质、做种数健康）；
  3. 提交给 **qBittorrent Web API** 后**立即结束 LLM 调用（省 Token）**；
  4. **按集挑文件**：追更只缺单集但命中全集包时，自动通过 qBittorrent API 将不需要的集数优先级设为 `0`（不下载）；
  5. 巡影后台每 30 秒纯 HTTP 轮询 qBittorrent 状态（0 Token），下载完成后同卷秒级移动入库到 `/data/media/...`，随即删除任务及残留原文件、标记 `obtained`、推送通知，飞牛影视自动识别入库。

### 通道 2：免费网盘链接 → aria2 兜底（覆盖冷门国产剧 / 无磁力资源）
- **触发条件**：仅当通道 1 未搜到健康磁力/种子（或做种数为 0），而 PanSou 搜到了可用网盘分享链接时自动降级触发。
- **免费策略**：
  - 优先挑选 **天翼云盘 / 移动云盘**（免费不限速）的分享链接；若仅有夸克/123 等免费限速链接，也可降级拉取。
  - 通过 **OpenList（挂载免费网盘）** 转存到临时目录并提取下载直链 + Header（Referer / User-Agent / Cookie），推送给 **aria2 RPC** 下载到 `/data/downloads/aria2`。
  - **防卡死保护**：
    - `aria2` 并发限制为同时最多 1~2 个网盘直链任务，避免触发免费账号风控；
    - 断点续传 + 超时保护（如 6 小时无进度自动判失败并计入巡检 2 次熔断）；
    - 下载完成后移入 `/data/media/...` 并自动清理网盘临时转存文件（不占免费网盘容量）。

---

## 四、巡影 & 手机 App 改造清单（分 3 阶段）

### Phase 1：基础设施与编排
1. 在 PVE 上部署 Debian VM（`mihomo` TUN + `socks5h://:7890` + T3 Code）和飞牛 fnOS VM（核显直通 + 存储池 `/vol1`）。
2. 在 `deploy/docker-compose.yml` 新增可选 `local-nas` profile：`qbittorrent`、`prowlarr`、`aria2`、`openlist`，统一挂载 `/vol1/1000/dockdesk-media:/data`。
3. 飞牛 OS 上**全新安装**拉起整套服务（不做旧库迁移，零历史包袱）。

### Phase 2：巡影后端改造（`apps/scout`）
1. **新增 `local` 工作区类型**（`connected_storages` 支持 `provider: "local"`），与现有网盘工作区共存。
2. **新增 `LocalStorageExecutor`**：
   - 本地目录扫描盘点（识别已存在的 `S01E01` 文件，避免重复下载）；
   - 同卷秒级移动入库 + 规范重命名（适配飞牛影视）；
   - 清理/删除本地文件与取消追踪。
3. **新增下载引擎与异步状态机**：
   - `QBittorrentClient`（添加磁力/种子、按集过滤文件、查询进度、删除任务及原文件）；
   - `Aria2Client`（提交带自定义 Header 的 HTTP 直链、查询进度、取消任务）；
   - 扩展 `workflow_runs` 增加 `downloading` 状态与 30 秒后台轮询器（0 Token）。
4. **新增 `Prowlarr` 搜索适配器**：与官方 `PanSou` 并行聚合候选资源，在选源策略中遵循「优先健康磁力 → 无磁力再降级免费网盘 aria2」。

### Phase 3：DockDesk 手机 App 升级（`apps/mobile`）
1. **活动页实时下载卡片**：对 `downloading` 状态展示实时下载进度条、下载速度（MB/s）、剩余时间、来源标签（`BT / qBittorrent` 或 `网盘直链 / aria2`）以及「取消下载」按钮。
2. **工作区管理**：支持切换/查看「本地 NAS」工作区及其磁盘剩余空间。

---

## 五、已敲定实施决策

1. **BT 防吸血与下完即清策略（保护家宽上传、避免 PCDN 误判）**：
   - 不保留做种：下载完成后巡影立即将视频文件 **同卷秒级移动（rename/move）** 到 `/data/media/...`，随后调用 qBittorrent API **直接删除任务及残留原文件**，既不占额外空间也不持续上传。
   - 下载期间保护：直接使用 **qBittorrent Enhanced Edition**（内置屏蔽迅雷与恶意吸血 Peer，100% 兼容原版 Web API，无需额外运行 Java 版 PeerBanHelper 省 300~500MB 内存），同时配置全局上传限速（建议 `50~100 KB/s`），保护家宽上行带宽。
2. **网盘 aria2 兜底方案**：
   - 届时新注册免费的 **天翼云盘 / 移动云盘**（免费不限速）挂载到 OpenList，作为无磁力资源时的 aria2 兜底下载通道；下完自动清理网盘临时转存文件。
3. **部署方式：全新安装（不做旧库迁移）**：
   - 零刻 ME Pro 飞牛 OS 上直接使用新版 `deploy/docker-compose.yml` 全新拉起，零历史包袱，干净清爽。
4. **PanSou 保持官方镜像零侵入**：
   - 不修改 PanSou 源码，BT 站搜索全部交给官方 Prowlarr 容器。
