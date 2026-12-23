# DockDesk 网页端 UI 全面重设计规范与开发计划（Apple Liquid Glass 版）

> **目标仓库**：[`o0521z/dead`](https://github.com/o0521z/dead)（DockDesk Suite Monorepo）→ `apps/scout/apps/web`  
> **技术栈**：Next.js 16 · React 19 · TypeScript · 自定义 CSS（无外部 UI 框架重耦合）· `lucide-react`  
> **上架目标**：飞牛官方应用商店（fnOS Official App Store）  
> **已定稿交互原型**：[`prototypes/web-ui-preview.html`](./prototypes/web-ui-preview.html)  
> **当前状态**：设计已定稿，待零刻 ME Pro / NAS 设备就位后按本计划分阶段开发落地。

---

## 一、改版背景与核心原则

### 1.1 为什么要彻底重做
当前 `apps/scout/apps/web` 仍沿用上游 `fancydirty/mediary-scout` 的 Spotify 风格设计语言（`#121212` 纯炭黑 + `#1ed760` 荧光绿 + 264px 左侧固定边栏 + 绿色光圈图标），且交互模型围绕“多网盘存储工作区”构建。面向**飞牛官方应用商店**发布，需要：
1. **完全独立的视觉语言与品牌识别**：升级为 **Apple.com / macOS 26 级 Liquid Glass（液态玻璃）** 双主题视觉体系，品牌统一为 **DockDesk**。
2. **对齐本地 NAS 产品架构**：我们的项目是**多种获取方式，而非多种存储方式**——BT/磁力主力（`Prowlarr + qBittorrent`）与网盘直链兜底（`PanSou + OpenList + aria2`）均由 **Agent 自动决策调度**，最终统一落盘整理到唯一的**本地 NAS 媒体库（`/data/media`）**，直供飞牛影视播放。
3. **去 AI 味（Kill AI Slop）设计工程约束**：遵循 Emil Design Engineering / Vercel Web Design Guidelines / Impeccable 原则——拒绝泛滥的霓虹渐变发光按钮、拒绝无意义装饰星标、拒绝鼠标追光晃动、拒绝 SaaS KPI 卡片堆砌，保证极高对比度与克制的物理动效。

### 1.2 已确认的界面减法清单（务必严格执行）
| 移除/调整项 | 改造说明 |
| :--- | :--- |
| **左侧 264px 固定侧边栏** | 彻底移除 `AppSidebar` 左侧栏，改为桌面端悬浮液态玻璃顶栏 + 移动端底部悬浮液态玻璃 Dock |
| **左上角品牌副标题** | 去掉“巡影 · Mediary Scout / 多网盘媒体 agent”两行字，精简为 **新图标 + `DockDesk`** 单行胶囊 |
| **多网盘工作区切换器** | 彻底移除右上角 `WorkspaceSwitcher` 下拉切换器与前台多工作区概念，改为单一本地 NAS 媒体库 |
| **媒体库「同步网盘」按钮** | 移除 `LibrarySyncButton`，媒体库右上角仅保留「立即巡检」主操作 |
| **设置页重复深浅色开关** | 不在设置页重复放置主题开关，深浅色切换统一收敛到页面右上角日食液态玻璃按钮 |
| **底部 GitHub / 打赏页脚** | 彻底移除页面底部的 `GitHubNameplate` 与 `SupportAuthorLink` 页脚栏（开源协议保留在仓库 `LICENSE` 与 `THIRD_PARTY_NOTICES.md`） |
| **鼠标追光动效** | 不添加任何跟随鼠标的光斑或摆动灯束，液态玻璃统一使用优雅的静态斜角光学高光边棱 |

---

## 二、全新品牌与视觉系统（Design System）

### 2.1 新应用图标（`apps/scout/apps/web/app/icon.svg`）
彻底替换原 `#1ED760` Spotify 绿色圆圈光圈图标，采用**暗夜黑曜石圆底 + 暖香槟金影院取景框四角 + 中央放映光锥三角**设计：
- 渐变底：`#272932 → #0B0C10`，外圈 `1.4px` `rgba(255,255,255,0.2)` 细高光描边；
- 金色图形：`#FAE1A8 → #C98E2E` 线性渐变；
- 适用于浏览器 Favicon、左上角 `DockDesk` 胶囊、登录页主视觉及飞牛应用商店图标源文件基础。

### 2.2 双主题 Design Tokens（CSS Custom Properties）

#### 深色模式（`[data-theme="dark"]` · Space Black 暗夜放映室）
```css
:root, [data-theme="dark"] {
  color-scheme: dark;
  --bg: #050608;
  --bg-subtle: #0c0d12;
  --surface: rgba(255, 255, 255, 0.06);
  --surface-hover: rgba(255, 255, 255, 0.11);
  --surface-solid: #121318;

  /* Apple Dark Liquid Glass */
  --glass-bg: linear-gradient(145deg, rgba(30, 32, 42, 0.66) 0%, rgba(16, 17, 23, 0.74) 100%);
  --glass-bg-strong: linear-gradient(145deg, rgba(28, 30, 39, 0.84) 0%, rgba(14, 15, 20, 0.92) 100%);
  --glass-border: rgba(255, 255, 255, 0.13);
  --glass-rim-top: rgba(255, 255, 255, 0.26);
  --glass-rim-bottom: rgba(255, 255, 255, 0.05);
  --glass-shadow: 0 18px 44px rgba(0, 0, 0, 0.52), 0 2px 10px rgba(0, 0, 0, 0.34);

  /* Typography */
  --ink: #f5f5f7;
  --ink-secondary: rgba(245, 245, 247, 0.78);
  --ink-muted: rgba(245, 245, 247, 0.56);
  --btn-primary-bg: #f5f5f7;
  --btn-primary-ink: #0a0a0d;

  /* Accents & Semantic */
  --accent: #e0b462;
  --accent-bright: #f2cf88;
  --accent-soft: rgba(224, 180, 98, 0.16);
  --accent-line: rgba(224, 180, 98, 0.38);
  --ok: #3cd08f;      --ok-bg: rgba(60, 208, 143, 0.15);
  --info: #69acff;    --info-bg: rgba(105, 172, 255, 0.15);
  --warn: #f5a051;    --warn-bg: rgba(245, 160, 81, 0.16);
  --danger: #ff7377;
}
```

#### 浅色模式（`[data-theme="light"]` · Apple.com 瓷白水晶）
```css
[data-theme="light"] {
  color-scheme: light;
  --bg: #f5f5f7;
  --bg-subtle: #ebebf0;
  --surface: rgba(255, 255, 255, 0.72);
  --surface-hover: rgba(255, 255, 255, 0.94);
  --surface-solid: #ffffff;

  /* Crystal Clear Apple Liquid Glass */
  --glass-bg: linear-gradient(145deg, rgba(255, 255, 255, 0.86) 0%, rgba(255, 255, 255, 0.64) 55%, rgba(255, 255, 255, 0.82) 100%);
  --glass-bg-strong: linear-gradient(145deg, rgba(255, 255, 255, 0.94) 0%, rgba(248, 249, 252, 0.88) 100%);
  --glass-border: rgba(15, 23, 42, 0.08);
  --glass-rim-top: rgba(255, 255, 255, 1);
  --glass-rim-bottom: rgba(15, 23, 42, 0.045);
  --glass-shadow: 0 12px 34px rgba(15, 23, 42, 0.065), 0 2px 8px rgba(15, 23, 42, 0.035);

  /* Authentic Apple.com Official Typography */
  --ink: #1d1d1f;
  --ink-secondary: #424245;
  --ink-muted: #6e6e73;
  --btn-primary-bg: #1d1d1f;
  --btn-primary-ink: #ffffff;

  /* Accents & Semantic */
  --accent: #0071e3;
  --accent-bright: #0066cc;
  --accent-soft: rgba(0, 113, 227, 0.10);
  --accent-line: rgba(0, 113, 227, 0.30);
  --ok: #13854e;      --ok-bg: rgba(19, 133, 78, 0.10);
  --info: #0066cc;    --info-bg: rgba(0, 102, 204, 0.10);
  --warn: #b85c00;    --warn-bg: rgba(184, 92, 0, 0.11);
  --danger: #d70015;
}
```

### 2.3 液态玻璃统一材质规范（`.liquid-glass`）
- `backdrop-filter: blur(36px) saturate(210%)`（搭配 `-webkit-backdrop-filter`）；
- `::before` 伪元素使用 `mask-composite: exclude` 绘制 `1.2px–1.35px` 静态 `142deg` 斜角光学高光边棱，深浅模式独立调优；
- 所有交互动效遵循 `cubic-bezier(0.22, 1, 0.36, 1)`，按钮按压反馈 `transform: scale(0.965)`，数字统一 `font-variant-numeric: tabular-nums`。

### 2.4 双主题专属动态背景（`BackdropStage`）
- **深色模式 · 暗夜流动 35mm 电影胶片带**：
  - 3 条斜向（`-11deg`）不同景深虚化（`blur(9px / 14px / 11px)`）的 35mm 赛璐珞胶片带，带上下齿孔与 7 组电影调色画格，分别以 `64s / 82s / 96s` 正反向纯 GPU `translate3d(-50%, 0, 0)` 无缝匀速流动；
  - 叠加径向柔暗阅读遮罩，确保前景卡片与文字 100% 清晰锐利。
- **浅色模式 · Apple Park 晨光云霓（Morning Prism）**：
  - 切换浅色模式时胶片层平滑淡出，交叉淡入苹果官网页白底（`#F5F5F7`）+ 4 团大半径虚化（`blur(88px)`）缓慢呼吸漂移的晴空蓝 / 玉兰紫 / 暖桃白 / 冰青水彩云雾 + 玻璃幕墙斜射日光柔光条纹；
  - 让白水晶液态玻璃卡片自然折射出柔和冷彩层次，零发脏、零杂乱。
- **无障碍与省电**：遵循 `@media (prefers-reduced-motion: reduce)` 时自动暂停背景动画。

---

## 三、标志性交互组件：日食液态玻璃深浅切换按钮（`EclipseThemeToggle`）

参考 `@matteodotsui` 演示视频 1:1 设计的三段式光学动效组件，固定位于顶栏最右侧：
1. **结构**：`76×38px` 磨砂液态玻璃胶囊轨道（内含左右极简太阳/弯月轮廓占位符）+ `32×32px` 悬浮光学折射玻璃球透镜（左上高光弧 + 右下焦散反光）。
2. **三段式日食动效**：
   - **Stage 1（`0ms`）**：玻璃球平滑滑向轨道正中并轻微液态拉伸（`scale(1.06, 0.96)`），内部图形收敛为**暗核 + 暖金日食日冕光环**（`box-shadow: 0 0 0 1.3px #ffe8b6, 0 0 8px 1.5px rgba(245,208,130,0.92)`）；
   - **Stage 2（`280ms`）**：在日全食峰值瞬间切换 `<html data-theme>`，触发整页液态玻璃与深/浅专属背景平滑交叉淡变；
   - **Stage 3（`640ms`）**：玻璃球滑入目标停靠位，日食光环展开为清晰的**太阳（浅色，居左）**或**发光弯月（深色，居右）**。
3. **主题持久化与防闪烁**：
   - 状态持久化至 `localStorage["dockdesk-theme"]`（未设置时跟随 `prefers-color-scheme`）；
   - 在 `app/layout.tsx` `<head>` 注入极简同步内联脚本，在首帧绘制前写入 `document.documentElement.dataset.theme`，彻底杜绝 SSR/刷新时的黑白闪烁。

---

## 四、导航架构与 7 大页面规范

### 4.1 全局导航壳（`TopNavbar` + `MobileDock`）
- **桌面端（`> 920px`）**：Sticky 悬浮三段式布局（`max-width: 1360px`）：
  - 左：**`DockDesk`** 液态玻璃品牌胶囊（图标 + 名称）；
  - 中：**液态玻璃分段胶囊导航**（带物理滑动指示器 `nav-slider`）：`搜索` · `媒体库` · `活动`（带运行中计数） · `通知`（带未读数） · `设置`；
  - 右：**日食液态玻璃主题切换器**。
- **移动端 / 飞牛窄窗（`<= 920px`）**：顶部保留左 `DockDesk` + 右日食开关，底部自动出现**悬浮液态玻璃 5 Tab Dock**（支持全面屏 `safe-area-inset-bottom`）。

### 4.2 各页面布局与核心交互

1. **发现与搜索（`/`）**
   - **Apple TV+ 画廊式 Hero 轮播**：大圆角（`30px`）全幅背景图、评分 + OMDb 烂番茄评分 + 年份与标签、高对比纯白主 CTA（「立即获取 / 查看详情」）+ 液态玻璃次按钮；
   - **液态玻璃搜索胶囊**：支持 `⌘K` 全局快捷键聚焦，右侧内嵌 `TMDB 影视 / AniList 番剧` 切换胶囊；
   - **热门发现 2:3 海报墙**：每张海报带 1px 内描边防融底、单角精简状态徽章、底部极细进度条、悬停柔和浮起 + 磨砂玻璃快捷按钮。
2. **媒体库（`/?tab=library`）**
   - 顶栏标题「媒体库」+ 副标题「本地 NAS 媒体库（`/data/media`）· 自动巡检并保持影视完整无缺集，直供飞牛影视播放」，右上角**仅保留「立即巡检」**按钮；
   - 中部采用**一行式液态玻璃汇总筛选条**（`在库数 / 追更中 / 有缺集 / 已入库体积` + `全部 / 追更中 / 有缺集 / 已全部入库` 胶囊筛选），取代笨重的多列 KPI 卡片；
   - 下方为 2:3 宽屏海报墙。
3. **影视 / 番剧详情页（`/show/[tmdbId]` & `/anime/anilist/[anilistId]`）**
   - 全幅虚化背景头图卡片（含返回按钮、2:3 海报、评分 + 烂番茄、简介、主 CTA「补齐缺失集 / 获取全季」、「换源 / 洗版」、「取消追踪」）；
   - 分季切换胶囊 + 液态玻璃单集状态网格（显示画质、体积、缺集/下载中状态及单集换源入口）；
   - 底部液态玻璃 **「给 Agent 留言 · 选源记忆」** 卡片。
4. **活动页（`/activity`）**
   - 展示实时任务进度条、吞吐速度、步骤轨迹胶囊与「**取消获取**」按钮（对接 `cancel-acquisition`）；
   - 清晰区分双通道标签：`BT 主力 · qBittorrent` 与 `Agent 自动降级 · aria2 直链`。
5. **通知页（`/notifications`）**
   - 按日期分组的液态玻璃通知卡片（海报缩略图 + 状态徽章 + 体积 + 相对时间），右上角「全部标为已读」，文案统一指向本地 NAS 入库与飞牛影视刮削。
6. **设置中心（`/settings`）**
   - 顶部 5 分区胶囊切换：`存储与获取通道` · `服务与接口` · `偏好设置` · `巡检` · `更新`；
   - **`存储与获取通道`（核心改造）**：
     - **左卡：本地 NAS 统一媒体库 + BT 主力通道**
       - 媒体库根目录（`/data/media`）、下载临时目录（`/data/downloads`，单卷秒移校验）、存储池可用空间健康状态；
       - 主力通道 `qBittorrent + Prowlarr` 状态与连通测试。
     - **右卡：网盘兜底通道（`PanSou + OpenList + aria2`）**
       - **优先兜底（免费不限速推荐）**：**天翼云盘**、**移动云盘**；
       - **更多网盘扩展（有会员按需自由配置）**：**115、夸克、123、百度、阿里云盘**；
       - **状态机制**：**配置即启用、未配置即关闭、支持随时退出登录**（已启用显示「测试」+「退出登录」，未配置显示「配置登录」），全部由 Agent 在 BT 无健康源时按优先级自动调度，入库后自动清理网盘临时文件。
   - **`偏好设置`**：仅放「画质与字幕偏好」+「ntfy / Webhook 推送通知」（不重复放主题开关）。
   - **`服务与接口` / `巡检` / `更新`**：延续现有真实表单能力，全部套用液态玻璃卡片与统一输入框样式。
7. **登录 / 认领页（`/login`）**
   - 复用双主题动态背景，居中展示液态玻璃密码卡片 + DockDesk 图标，支持局域网免登提示与外网访问密码登录。

---

## 五、分阶段开发实施计划（待 NAS 到位后执行）

### Phase 1：基础架构与主题底座（`apps/scout/apps/web`）
1. 替换 `app/icon.svg` 为全新 DockDesk 影院取景器图标，更新 `app/layout.tsx` 的 `metadata.title` 为 `DockDesk` 并注入防闪烁主题脚本。
2. 新增客户端组件：
   - `components/theme-provider.tsx`（管理 `dark / light` 状态与 `localStorage` 持久化）
   - `components/eclipse-theme-toggle.tsx`（日食液态玻璃切换按钮）
   - `components/backdrop-stage.tsx`（深色流动 35mm 胶片 + 浅色 Apple Park 晨光云霓）
   - `components/top-navbar.tsx`（桌面悬浮三段式液态玻璃顶栏 + 滑动指示器 + 移动端悬浮底栏）
3. 重写 `app/globals.css` 与更新 `DESIGN.md`：废弃原 5,708 行 Spotify 深绿样式，构建结构清晰的 Apple Liquid Glass 双主题样式体系。

### Phase 2：页面壳迁移与清理
1. 将 `/`, `/show/[tmdbId]`, `/anime/anilist/[anilistId]`, `/activity`, `/notifications`, `/settings`, `/login`, `/foreign-work/[workflowRunId]` 全部从旧 `AppSidebar` 切换至 `TopNavbar` 宽屏画布布局。
2. 移除页面中的 `GitHubNameplate`、`SupportAuthorLink`、`WorkspaceSwitcherLoader`、`LibrarySyncButton` 及 `public/support/` 冗余旧图（兼容后端路由不受破坏）。

### Phase 3：本地 NAS 与自动兜底通道对接（配合零刻 ME Pro 后端改造）
1. 在 `settings/page.tsx` 实现「存储与获取通道」双卡：对接本地 NAS 目录校验与磁盘余量 API、qBittorrent/Prowlarr 测试接口、以及天翼/移动优先 + 扩展网盘的「配置即启用 / 退出登录即关闭」状态持久化。
2. 在 `components/activity-feed.tsx` 对接 `downloading` 状态，实时展示 qBittorrent / aria2 下载进度、网速、通道标签与「取消获取」按钮。
3. 在 `app/page.tsx` 实现全幅 Hero 轮播（取自热门/推荐缓存首 3 条）与 `⌘K` 搜索胶囊。

### Phase 4：验证与飞牛商店上架自检
1. 执行 `npm run typecheck`、`npm run lint`、`npm test` 确保 0 报错。
2. 在桌面宽屏（1440×900）、飞牛弹窗尺寸（1100×720）与手机竖屏（393×852）下分别验证**深色与浅色**全部 7 个页面：
   - 无文字低对比度糊底；
   - 无水平溢出或元素挤压；
   - 日食切换按钮与双背景过渡顺滑且刷新不闪烁；
   - 无残留上游作者视觉元素或废弃网盘工作区入口。
