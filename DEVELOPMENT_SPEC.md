# Docker 聚合移动端 App（类飞牛OS 风格）开发方案与 UI 设计规范

> **文档用途**：本规范面向云端 AI 开发代理（如 **Codex Cloud**）与开发者，作为可直接执行开发的工程规格说明书（Spec）。
> **技术栈**：Flutter（iOS / Android 跨平台）
> **核心理念**：借鉴 **飞牛OS（fnOS）手机 App** 的消费级卡片美学与“登录即同步”体验，打造一个**多 Docker 项目聚合前端 App**。用户通过宿主机 `dockge-o0521` 登录后，自动同步并绑定当前 Docker 中的所有项目与端口，以类似“手机应用桌面”的形态点击图标进入不同 Docker 项目的专属原生面板。
> **控制平面**：[`QFgood/dockge-o0521`](https://github.com/QFgood/dockge-o0521)
> **首个原生适配业务项目**：[`QFgood/mediary-scout-o0521`](https://github.com/QFgood/mediary-scout-o0521)（巡影 · 多元数据版）

---

## 目录

1. [产品定位与整体架构](#1-产品定位与整体架构)
2. [技术选型与依赖规范](#2-技术选型与依赖规范)
3. [插件化微应用（Micro-App）架构设计](#3-插件化微应用micro-app架构设计)
4. [UI 设计系统（飞牛OS 风格）与页面线框图](#4-ui-设计系统飞牛os-风格与页面线框图)
5. [控制平面接口契约：`dockge-o0521`](#5-控制平面接口契约dockge-o0521)
6. [首个适配模块规范：`mediary-scout-o0521`（巡影）](#6-首个适配模块规范mediary-scout-o0521巡影)
7. [工程目录结构](#7-工程目录结构)
8. [分阶段开发任务与验收标准（Codex Cloud 执行清单）](#8-分阶段开发任务与验收标准codex-cloud-执行清单)
9. [Mock 调试模式与自动化测试要求](#9-mock-调试模式与自动化测试要求)

---

## 1. 产品定位与整体架构

### 1.1 核心用户旅程
1. **登录绑定**：打开 App → 进入登录页 → 填写宿主机 **IP/域名、端口（默认 `5001`）、账号、密码**（支持 HTTP/HTTPS 切换与可选 2FA 验证码）→ 点击登录。
2. **自动同步项目与端口**：登录 `dockge-o0521` 成功后，App 自动拉取该宿主机上所有 Docker Stack/项目、运行状态、暴露端口与访问 URL（`x-dockge.urls`）。
3. **应用桌面（Launcher）**：进入类飞牛OS 风格的首页桌面：
   - **已原生适配的项目**（例如自动识别到的 `mediary-scout`）：带有专属图标、状态指示灯与“原生面板”标识，点击直接进入 **Flutter 原生业务界面**。
   - **未原生适配的通用项目**：自动归类到“其他 Docker 服务”，点击可查看运行状态、端口列表、启停控制，或通过内置 WebView / 外部浏览器打开其 WebUI。
4. **可扩展性**：未来新增第 2 个、第 3 个 Docker 项目前端时，只需在 `lib/modules/<app_id>/` 下新增模块并在注册表中注册，主框架（登录、同步、桌面、主题、多节点切换）零修改。

### 1.2 系统拓扑图

```text
┌─────────────────────────────────────────────────────────────────────────┐
│                     Flutter 手机 App (DockDesk)                          │
│  ┌──────────────┐  ┌─────────────────────────┐  ┌────────────────────┐  │
│  │ 登录与多节点 │  │ 类飞牛OS 应用桌面 (Home) │  │ 模块注册中心        │  │
│  │ IP/Port/Auth │  │ 状态总览 + 应用图标墙    │  │ AppModuleRegistry  │  │
│  └──────┬───────┘  └────────────┬────────────┘  └─────────┬──────────┘  │
│         │                       │                         │             │
│  ┌──────▼───────────────────────▼───────┐   ┌─────────────▼──────────┐  │
│  │  Dockge Control Client               │   │ 业务模块 (Micro-Apps)   │  │
│  │  - 模式A: REST API (优先, 待后端新增) │   │ 1. MediaryScoutModule  │  │
│  │  - 模式B: Socket.IO v4 (兼容现有)     │   │ 2. GenericDockerModule │  │
│  │  - 模式C: Mock (云端开发与测试)       │   │ 3. [未来扩展模块...]    │  │
│  └──────────────────┬───────────────────┘   └─────────────┬──────────┘  │
└─────────────────────┼─────────────────────────────────────┼─────────────┘
                      │ HTTP(S) / WS (默认 :5001)           │ HTTP(S) (自动发现端口, 如 :3000)
                      ▼                                     ▼
        ┌──────────────────────────┐         ┌──────────────────────────┐
        │   dockge-o0521 (控制面)   │         │  mediary-scout-o0521     │
        │  - 鉴权 (JWT)            │         │  - REST Agent API        │
        │  - Stack/端口/URL 同步    │         │  - Web REST API & Cookie │
        │  - 容器启停控制           │         │  - 4大网盘扫码 API       │
        └──────────────────────────┘         └──────────────────────────┘
```

---

## 2. 技术选型与依赖规范

> **重要工程原则（适配 Codex Cloud 云端编译/测试）**：
> 为避免云端环境中 `build_runner` / 代码生成冲突导致的构建失败，**数据模型层统一手写简洁的不可变 Dart 类（`fromJson` / `toJson` / `copyWith`）**，不强制依赖 `freezed` 或 `riverpod_generator`。

### 2.1 环境要求
* **Flutter SDK**：`>= 3.24.0`（Dart `>= 3.5.0`）
* **支持平台**：Android（minSdk 23+）、iOS（iOS 13.0+）

### 2.2 推荐依赖清单 (`pubspec.yaml`)

```yaml
dependencies:
  flutter:
    sdk: flutter
  flutter_riverpod: ^2.6.1          # 状态管理（手写 Provider / AsyncNotifier，无需 codegen）
  go_router: ^14.6.2                # 声明式路由与模块跳转
  dio: ^5.7.0                       # HTTP 客户端（拦截器、超时、日志）
  dio_cookie_manager: ^3.1.1        # Mediary Scout mt_session Cookie 管理
  cookie_jar: ^4.0.8                # Cookie 持久化
  socket_io_client: ^3.0.2          # 兼容现有 dockge-o0521 Socket.IO v4 协议
  flutter_secure_storage: ^9.2.2    # 安全存储 JWT、密码、Agent Token
  shared_preferences: ^2.3.3        # 存储主题、节点列表、未读通知时间戳
  cached_network_image: ^3.4.1      # 电影/动漫海报缓存
  webview_flutter: ^4.10.0          # 通用 Docker WebUI 及 Mediary Scout 低频页面兜底
  url_launcher: ^6.3.1              # 外部浏览器打开链接
  intl: ^0.19.0                     # 日期格式化（通知日报分组）
  shimmer: ^3.0.0                   # 骨架屏加载动画

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^5.0.0
```

---

## 3. 插件化微应用（Micro-App）架构设计

为了让 App 像“手机系统桌面”一样承载多个 Docker 项目前端，必须严格解耦 **宿主壳（Host Shell）** 与 **业务模块（DockerAppModule）**。

### 3.1 统一模块接口 (`lib/core/module/docker_app_module.dart`)

```dart
/// 已同步的 Docker 项目实例信息（由 Dockge 控制面提供）
class BoundDockerApp {
  final String stackName;          // Stack 名称，如 "mediary-scout"
  final String displayName;        // 显示名，如 "巡影 Mediary Scout"
  final String host;               // 宿主机 IP/域名（继承自登录节点）
  final int? port;                 // 自动解析出的主 Web 端口，如 3000
  final String scheme;             // "http" 或 "https"
  final String? customUrl;         // 若配置了 x-dockge.urls 则优先使用
  final DockerStackStatus status;  // running / exited / unknown / draft
  final int runningContainers;     // 运行中容器数
  final List<String> urls;         // 所有可用访问地址
  final String? matchedModuleId;   // 匹配到的原生模块 ID（null 表示使用通用模块）

  String get baseUrl {
    if (customUrl != null && customUrl!.isNotEmpty) {
      return customUrl!.endsWith('/')
          ? customUrl!.substring(0, customUrl!.length - 1)
          : customUrl!;
    }
    return port != null ? '$scheme://$host:$port' : '$scheme://$host';
  }
}

/// 所有原生 Docker 应用面板必须实现的接口
abstract class DockerAppModule {
  /// 全局唯一模块 ID，如 "mediary_scout"
  String get id;

  /// 模块展示名
  String get displayName;

  /// 模块副标题/简介
  String get description;

  /// 桌面应用图标（Material Icon 或本地 Asset 路径）
  IconData get icon;

  /// 品牌主题强调色（用于桌面图标底色和模块内强调色）
  Color get brandColor;

  /// 自动识别规则：判断从 Dockge 同步来的 Stack 是否属于本模块
  /// 规则示例：stackName 包含 "mediary" 或 "scout"，或 URL/镜像特征命中，或支持用户手动绑定
  bool matches(BoundDockerApp app);

  /// 构建该模块的根页面（传入已绑定的实例上下文）
  Widget buildEntryPage(BuildContext context, BoundDockerApp app);
}
```

### 3.2 自动匹配与手动绑定机制
1. **自动匹配**：登录同步完 `List<BoundDockerApp>` 后，遍历 `AppModuleRegistry.modules`：
   - 对 `mediary_scout`：匹配 `stackName.toLowerCase()` 包含 `mediary`、`scout`、`mediatrack`，或 `urls` / `compose` 中特征命中；同时支持探测 `GET <baseUrl>/api/health` 返回 `{"status":"ok"}`。
2. **手动关联（兜底）**：如果用户给 Stack 起了自定义名字（比如叫 `my-movies`），用户在桌面长按该应用卡片 → 选择“绑定原生面板” → 手动指定为 `巡影 (Mediary Scout)` 并覆盖端口（默认 `3000`），绑定关系持久化到 `SharedPreferences`。

---

## 4. UI 设计系统（飞牛OS 风格）与页面线框图

### 4.1 视觉与色彩规范（Design Tokens）
严格遵循 **飞牛OS（fnOS）现代消费级 NAS 美学**：高辨识度卡片、柔和圆角、克制的留白、沉浸式深色模式（默认跟随系统，支持手动切换）。

| Token | 浅色模式 (Light) | 深色模式 (Dark - 推荐主视觉) | 用途 |
| :--- | :--- | :--- | :--- |
| `bgCanvas` | `#F4F6F9` | `#0E1117` | 页面底层画布背景 |
| `bgSurface` | `#FFFFFF` | `#161B22` | 卡片、底部导航、弹窗背景 |
| `bgSurfaceElevated` | `#F8FAFC` | `#1F2630` | 次级容器、输入框、嵌套卡片 |
| `borderSubtle` | `#E5E9F0` | `#2A323E` | 1px 极细卡片描边（深色模式靠微弱描边区分层级） |
| `primary` | `#2563EB` | `#3B82F6` | 主按钮、选中态、品牌蓝（类飞牛蓝） |
| `textPrimary` | `#0F172A` | `#F1F5F9` | 主标题、正文 |
| `textSecondary` | `#64748B` | `#94A3B8` | 副标题、IP/端口辅助信息 |
| `statusRunning` | `#10B981` | `#34D399` | 运行中绿点 / 健康状态 |
| `statusWarning` | `#F59E0B` | `#FBBF24` | 排队中 / 有缺集 / 需关注 |
| `statusError` | `#EF4444` | `#F87171` | 已停止 / 失败 / 离线 |

* **圆角规范**：主卡片 `16px`，应用图标容器 `18px`（Squircle 感），按钮/输入框 `12px`，状态胶囊（Badge/Chip）`999px`。
* **间距规范**：页面左右安全边距 `16px`，卡片间距 `12px`，卡片内边距 `16px`。
* **字体规范**：标题加粗（`FontWeight.w600`/`w700`），IP/端口/集数/时间戳等数字统一开启 `FontFeature.tabularFigures()` 等宽数字对齐。

---

### 4.2 核心宿主页面线框图

#### 页面 A：登录与节点绑定页（`LoginPage`）
```text
+------------------------------------------+
|                                          |
|           [ 蓝色渐变 Squircle Logo ]      |
|                 DockDesk                 |
|         连接你的私有 Docker 服务          |
|                                          |
|  ┌────────────────────────────────────┐  |
|  │ 协议  [ HTTP v ]   IP / 域名        │  |
|  │ ┌──────────────┬─────────────────┐ │  |
|  │ │ 192.168.1.10 │ 端口: 5001      │ │  |
|  │ └──────────────┴─────────────────┘ │  |
|  │ 账号                               │  |
|  │ ┌────────────────────────────────┐ │  |
|  │ │ admin                          │ │  |
|  │ └────────────────────────────────┘ │  |
|  │ 密码                               │  |
|  │ ┌─────────────────────────────👁─┐ │  |
|  │ │ ••••••••••••                   │ │  |
|  │ └────────────────────────────────┘ │  |
|  │ ▸ 展开高级选项 (2FA验证码 / 节点名) │  |
|  │                                    │  |
|  │ [      登录并同步 Docker 项目      ] │  |
|  └────────────────────────────────────┘  |
|                                          |
|  最近连接的节点                           |
|  [ ● 家里NAS · 192.168.1.10:5001     > ]  |
|  [ ○ 公司测试机 · 10.0.0.5:5001      > ]  |
|                                          |
|         [ 进入 Mock 演示模式 ]            |
+------------------------------------------+
```
* **交互细节**：
  * 点击“登录并同步 Docker 项目”后，按钮进入 Loading 态，依次执行：**连接校验 → 账号密码认证获取 JWT → 同步 Stack 列表与端口 → 自动匹配原生模块 → 跳转桌面页**。
  * 若返回 `tokenRequired: true`，自动弹出 6 位 2FA TOTP 验证码输入框。
  * 底部保留低调的“进入 Mock 演示模式”入口，方便无真机后端时直接预览全部 UI 流程。

---

#### 页面 B：主框架与类飞牛OS 应用桌面（`DesktopShellPage`）
底部 3 个核心 Tab：**桌面（Apps）**、**容器（Stacks）**、**设置（Settings）**。

```text
+------------------------------------------+
| [ 家里NAS · 192.168.1.10 v ]   [↻]  [+] |  ← 顶部节点切换胶囊 + 刷新同步
+------------------------------------------+
| ┌──────────────────────────────────────┐ |
| │ ● 已连接 (LAN 直连)     Dockge v1.5  │ |  ← 宿主机状态概览卡
| │                                      │ |
| │  运行中 8    已停止 2    原生应用 1   │ |
| └──────────────────────────────────────┘ |
|                                          |
| 已适配原生应用                            |
| ┌────────────────┐  ┌────────────────┐   |
| │ [ 🎬 巡影图标 ] │  │ [ + 扩展占位 ] │   |  ← 大卡片/宫格，点击进入原生面板
| │ 巡影 Scout     │  │ 更多 Docker    │   |
| │ ● 运行中 :3000 │  │ 原生面板敬请期待│   |
| └────────────────┘  └────────────────┘   |
|                                          |
| 全部 Docker 服务 (6)           [筛选 v]  |
| ┌──────────┐ ┌──────────┐ ┌──────────┐   |
| │  [📦]    │ │  [🌐]    │ │  [📊]    │   |  ← 3列宫格图标，像手机桌面
| │  alist   │ │  nginx   │ │ grafana  │   |     点击进入通用面板或WebUI
| │ ● :5244  │ │ ● :8080  │ │ ○ 已停止 │   |     长按可“绑定原生面板/改端口”
| └──────────┘ └──────────┘ └──────────┘   |
|                                          |
+------------------------------------------+
|    [⊞ 桌面]     [📦 容器]     [⚙ 设置]   |
+------------------------------------------+
```

#### 页面 C：容器运维页（`StacksPage`）
* 卡片式列表展示所有从 `dockge-o0521` 同步来的 Stack：名称、状态呼吸灯、运行容器数、映射端口胶囊（点击可复制或打开）。
* 右侧提供快捷按钮：**启动 / 停止 / 重启**（仅在后端支持控制接口时启用，带二次确认弹窗）。

#### 页面 D：通用 Docker 详情页（`GenericDockerAppPage`）
* 针对尚未开发原生前端的 Docker 项目，点击桌面图标进入：
  * 顶部卡片：项目状态、访问地址（可手动编辑端口/URL）、快捷控制（重启/停止）。
  * 主按钮：**应用内打开 Web 面板**（调用 `webview_flutter` 全屏加载 `baseUrl`，带顶部刷新/前进/后退/外部浏览器打开栏）。

---

## 5. 控制平面接口契约：`dockge-o0521`

通过对 `QFgood/dockge-o0521` 源码的实际分析，其现状如下：
* 默认端口 `5001`，后端基于 **Express + Socket.IO v4**，原生客户端不带 `Origin` 头可直接建立连接。
* 现有版本**无业务 HTTP REST API**，但已定制新增了 **Dashboard 导航功能**（`dashboard:get`、`dashboard:stack`，支持读取 `x-dockge.urls` 和 `runningContainers`）。
* 现有 `getStack` 事件有副作用（会启动 `docker compose logs -f` PTY 进程），不适合批量拉取端口。

因此，Flutter 客户端的 `DockgeRepository` 设计为**双模式自适应架构**：

### 5.1 推荐新增的轻量 REST API 契约（供你在 `dockge-o0521` 中实现）
在 `dockge-o0521` 后端（`backend/dockge-server.ts` 注册 `express.json()` 及 `ApiRouter`，置于 `app.get("*")` 之前）新增以下 4 个接口，复用现有 `User.createJWT()` 与 `server.jwtSecret`：

#### 1) 登录接口：`POST /api/auth/login`
* **Request Body**：
  ```json
  { "username": "admin", "password": "your_password", "token": "123456" }
  ```
* **Response (200)**：
  ```json
  {
    "ok": true,
    "token": "<JWT_STRING>",
    "tokenRequired": false,
    "user": { "id": 1, "username": "admin" }
  }
  ```

#### 2) 核心同步接口：`GET /api/stacks`（Header: `Authorization: Bearer <JWT>`）
> 一次性返回所有 Stack、容器状态、**真实映射端口**与 `x-dockge.urls`，**无 PTY 日志进程副作用**。
* **Response (200)**：
  ```json
  {
    "ok": true,
    "primaryHostname": "192.168.1.10",
    "stacks": [
      {
        "name": "mediary-scout",
        "status": 3,
        "isManagedByDockge": true,
        "runningContainers": 3,
        "urls": ["http://192.168.1.10:3000"],
        "ports": [
          {
            "service": "web",
            "hostPort": 3000,
            "containerPort": 3000,
            "protocol": "tcp",
            "url": "http://192.168.1.10:3000"
          }
        ],
        "services": [
          { "service": "web", "name": "mediary-scout-web-1", "status": "running" },
          { "service": "postgres", "name": "mediary-scout-postgres-1", "status": "running" }
        ]
      }
    ]
  }
  ```
  > `status` 枚举沿用 Dockge 定义：`0=UNKNOWN`, `1=DRAFT`, `2=CREATED`, `3=RUNNING`, `4=EXITED`。

#### 3) 导航配置同步（可选）：`GET /api/dashboard`（Bearer JWT）
* 直接返回 `DashboardConfigStore.load()`（分组、手动链接、自定义名称/URL 覆写）。

#### 4) 容器控制（可选）：`POST /api/stacks/:name/:action`（Bearer JWT）
* `:action` ∈ `start | stop | restart | down`，返回 `{ "ok": true, "msg": "..." }`。

---

### 5.2 兼容现有 `dockge-o0521` 的 Socket.IO v4 降级适配器
在 `dockge-o0521` 尚未部署上述 REST API 时，App 探测 `POST /api/auth/login` 返回 404 或非 JSON（返回了 SPA HTML）时，**自动无缝降级为 Socket.IO v4 模式**：
1. 使用 `socket_io_client` 连接 `http(s)://<ip>:<port>`（transports: `['websocket']`）。
2. 发送 `login` 事件（`{ username, password, token }`），拿到 `{ ok: true, token }` 并持久化 JWT（下次重连用 `loginByToken`）。
3. 监听 `agent` 事件中的 `stackList`（或主动 `emit("agent", "", "requestStackList", cb)`）获取所有 Stack。
4. 对每个 Stack 调用轻量事件 `emit("agent", "", "dashboard:stack", stackName, cb)`（无 PTY 副作用！）获取 `links`（URL 与端口）和 `runningContainers`。
5. 若某个 Stack 未配置 `x-dockge.urls` 导致端口为空，桌面卡片显示“未检测到端口”，用户可在 App 内一键手动补填端口并持久化。

---

## 6. 首个适配模块规范：`mediary-scout-o0521`（巡影）

基于对 `QFgood/mediary-scout-o0521` 源码的完整分析，其本质是一个 **TMDB / AniList 双源智能影视动漫获取 Agent 系统**（默认端口 `3000`，支持 115 / 夸克 / 123 / 光鸭 / 天翼 5 大网盘工作区）。

### 6.1 模块连接与鉴权策略
`mediary-scout` 存在 3 种后端访问模式，Flutter 模块启动时先调用 `GET <baseUrl>/api/health` 与 `GET <baseUrl>/api/auth/bootstrap`，自动适配：
1. **局域网直通模式**（默认单用户内网）：无需登录，直接访问 Web REST API。
2. **账号密码 Session 模式**（远程或开启多用户时）：弹出模块内登录弹窗，调用 `POST /api/auth/login` 获取 `mt_session` Cookie（由 `Dio` + `CookieManager` 自动携带）。
3. **Agent Bearer Token 模式**（**强烈推荐用户在设置中填入 `MEDIA_TRACK_AGENT_TOKEN`**）：
   - 填入后，所有 `/api/agent/*` 接口自动携带 `Authorization: Bearer <token>`，完整解锁**双源搜索、发起获取/预定、媒体库列表、手动巡检、基础配置读写**。
   - **引导设计**：若 `/api/agent/*` 返回 `404` 或 `401`，页面友好提示“请配置 Agent API Token 以启用原生搜索与获取功能”，并提供一键填入入口。

---

### 6.2 精确 API 映射表（全部基于 `mediary-scout` 现有源码）

#### A. Agent REST API（需 `Authorization: Bearer <token>`）
| 功能 | Method & Path | 参数 | 核心返回字段 |
| :--- | :--- | :--- | :--- |
| **双源搜索** | `GET /api/agent/search` | `?query=<词>&source=tmdb\|anilist&type=movie\|tv` | TMDB: `items[{tmdbId, title, originalTitle, type, year, overview, posterPath, seasonNumbers}]`<br>AniList: `items[{anilistId, title, originalTitle, type, year, overview, posterUrl, episodeCount, reserve}]` |
| **发起获取/预定** | `POST /api/agent/acquire` | `{ query?, tmdbId?, anilistId?, type?, season?, storageId?, reserve? }` | 200: `{status: "requested"\|"already_tracked"\|"reserved", matched, message}`<br>409: `{status: "ambiguous", candidates: [...]}` |
| **媒体库列表** | `GET /api/agent/library` | `?storageId=cs_...`（可选） | `{count, items[{title, tmdbId, source?, anilistId?, type, year, seasonNumber, status, totalEpisodes, obtainedCount, missingAired[], connectedStorageId}]}` |
| **活动与近期事件** | `GET /api/agent/activity` | `?limit=30` | `{active[{workflowRunId, status, kind, title, seasonNumber, startedAt, connectedStorageId}], recent[{id, kind, title, body, createdAt}]}` |
| **立即巡检** | `POST /api/agent/patrol` | 无 | 巡检触发结果摘要 |
| **读取配置** | `GET /api/agent/config` | 无 | `llm`, `qualityPreference`, `preferredLanguage`, `dailySweepTime`, `pansouBaseUrl`, `prowlarr`, `push`, `storages[{id, brand, name}]` |
| **更新配置** | `PUT /api/agent/config` | 部分 JSON（注意：禁止回传含 `***` 的脱敏字段，不传 `storages`） | `{updated[], config}` |

#### B. Web REST API（局域网免密或 `mt_session` Cookie）
| 功能 | Method & Path | 参数 | 核心返回字段 |
| :--- | :--- | :--- | :--- |
| **健康检查** | `GET /api/health` | 无 | `{status: "ok"}` |
| **鉴权引导** | `GET /api/auth/bootstrap` | 无 | `{needsClaim, singleUser, passwordSet, remote}` |
| **登录** | `POST /api/auth/login` | `{username, password}` | `{ok: true}` + `Set-Cookie: mt_session` |
| **详细活动队列** | `GET /api/activity` | `?w=<storageId>` | `{active[{runId, kind, tmdbId, anilistId, title, seasonNumbers, status, queuePosition, missingCount, progress{percent, obtained, needed, activity}}], recentCompleted[]}` |
| **取消排队任务** | `POST /api/activity/cancel` | `{runId}` | `{status: "cancelled"\|"not_cancellable"}` |
| **重试失败任务** | `POST /api/activity/retry` | `{runId}` | `{status: "retried"\|"not_retriable"}` |
| **未读通知检测** | `GET /api/notifications/meta` | `?w=<storageId>` | `{createdAts: string[]}` |
| **元数据健康灯** | `GET /api/metadata-health` | 无 | `{services[{service: "TMDB"\|"AniList", ok, latencyMs}]}` |
| **待关注提醒** | `GET /api/settings/attention` | `?w=<storageId>&items=1` | `{count, severity, items[]}` |
| **4大网盘扫码** | `/api/{115,quark,tianyi,pan123}/qrcode/*` | 见状态机：`POST qrcode` → `GET image` → `GET/POST status`(2s轮询) → `POST confirm` | 绑定网盘状态 |

> **海报图片拼接规则**：
> * TMDB `posterPath`（如 `/abc.jpg`）：拼接为 `https://image.tmdb.org/t/p/w342${posterPath}`（支持用户自定义镜像前缀）。
> * AniList `posterUrl`：直接使用完整 URL。

---

### 6.3 巡影（Mediary Scout）原生面板 UI 设计（5 Tab 架构）

进入巡影模块后，左上角保留 **返回桌面** 按钮，顶部右侧提供 **网盘工作区切换器**（当 `storages.length >= 2` 时显示，切换 `storageId` 全局生效）和 **打开原版 WebUI** 兜底按钮。

```text
+------------------------------------------+
| [← 桌面]   巡影 Scout   [☁ 115网盘 v] [🌐]|
+------------------------------------------+
|  ( 当前 Tab 页面内容区域 )                |
|                                          |
+------------------------------------------+
| [🔍搜索] [📚媒体库] [⚡活动②] [🔔动态] [⚙设置] |
+------------------------------------------+
```

#### Tab 1：搜索与获取（`ScoutSearchTab`）
* **顶部**：搜索框 + **数据源分段开关**（`TMDB` / `AniList`）；TMDB 模式下显示类型过滤 Chip（`全部` / `电影` / `剧集`）。
* **结果列表卡片**：左侧海报（2:3 比例，圆角 `10px`）+ 右侧标题/原名/年份/简介（最多 2 行）+ 底部操作区：
  * 电影：一键「获取」或「预定」按钮。
  * 剧集：点击弹出 **`SeasonPickerBottomSheet`**（展示 `seasonNumbers`，支持勾选单季/全季获取）。
  * 若 `/api/agent/acquire` 返回 `409 ambiguous`，弹出候选列表 BottomSheet 让用户二次确认。
* **空搜索态**：展示搜索历史记录胶囊 + 元数据连通状态指示条（`TMDB ● 120ms` / `AniList ● 210ms`）。

#### Tab 2：媒体库（`ScoutLibraryTab`）
* **顶部工具栏**：库内本地快速过滤搜索框 + 分类分段（`全部` / `电影` / `剧集` / `动漫`）+ 状态筛选 Chip（`全部` / `已完结` / `追更中` / `有缺集`）。
* **展示形式**：支持 **2~3 列海报网格** 与 **紧凑列表** 一键切换。
* **卡片信息**：海报 + 左上角状态角标（绿=已完结 / 蓝=追更中 / 橙=缺 X 集）+ 底部标题与进度条（`obtainedCount / totalEpisodes`）。
* **点击作品卡片 → `ScoutMediaDetailPage`**：
  * 展示海报、元数据摘要、各季获取进度与 **缺集标签列表**（`missingAired`）、一键重新发起获取/补缺。
  * 底部提供「在原版 Web 页查看详情（换源留言 / Agent 笔记）」按钮，平滑跳转内置 WebView 到 `<baseUrl>/show/<tmdbId>` 或 `/anime/anilist/<anilistId>`（无缝补齐目前仅在 Next.js RSC 中存在的深度功能）。

#### Tab 3：活动队列（`ScoutActivityTab`）
* **自动轮询**：页面可见时每 **3 秒** 轮询 `/api/activity`（若无权限则回落 `/api/agent/activity`），切后台自动暂停轮询。
* **3 个分组卡片区**：
  1. **获取中（Active）**：标题 + 季数 + 线性进度条（`progress.percent`）+ 实时 Agent 步骤文案（`progress.activity`，如“正在校验 115 网盘文件…”）。
  2. **排队中（Queued）**：显示队列位次与缺集数，提供红色「取消」按钮（带二次确认，调用 `POST /api/activity/cancel`）。
  3. **近期完成（Recent）**：完成状态胶囊，失败项提供「重试」按钮（调用 `POST /api/activity/retry`）。

#### Tab 4：动态 / 通知（`ScoutNotificationsTab`）
* 数据来源：`/api/agent/activity` 的 `recent` 列表，按日期分组（今天 / 昨天 / 具体日期）。
* 顶部提供「全部标记已读」按钮（记录最新时间戳到 `SharedPreferences`，驱动底部 Tab 红点）。

#### Tab 5：设置（`ScoutSettingsTab`）
* **连接与鉴权区**：当前实例地址（可覆盖端口）、Agent Bearer Token 输入与校验测试、Cookie 登录状态。
* **网盘绑定区**：展示已连 `storages` 列表 + 「扫码添加网盘」入口（支持 115 / 夸克 / 123 / 天翼 4 品牌，弹窗展示二维码并每 2 秒轮询状态）。
* **快捷配置区**（读写 `/api/agent/config`）：
  * 获取偏好：画质偏好（`qualityPreference`）、语言偏好（`preferredLanguage`）。
  * 巡检控制：每日巡检时间 + 醒目的 **「立即全量巡检」** 按钮（`POST /api/agent/patrol`）。
  * 元数据健康状态卡片（`/api/metadata-health`）与待处理提醒横幅（`/api/settings/attention`）。
* **高级设置兜底**：底部提供「打开完整 Web 设置页（SOCKS5 代理 / LLM / 推送渠道）」入口，内置 WebView 直达 `<baseUrl>/settings`。

---

## 7. 工程目录结构

Codex Cloud 应严格按照以下目录结构创建 Flutter 工程：

```text
lib/
├── main.dart
├── app.dart                                   # MaterialApp.router + 主题配置
├── core/
│   ├── theme/
│   │   ├── app_colors.dart                    # 第4节定义的浅色/深色 Token
│   │   └── app_theme.dart                     # ThemeData.light / ThemeData.dark
│   ├── network/
│   │   ├── dio_factory.dart                   # Dio + CookieManager + 日志拦截器
│   │   └── network_exceptions.dart            # 统一错误模型与中文提示映射
│   ├── storage/
│   │   ├── secure_store.dart                  # flutter_secure_storage 封装
│   │   └── prefs_store.dart                   # shared_preferences 封装
│   ├── router/
│   │   └── app_router.dart                    # go_router 路由表
│   └── module/
│       ├── bound_docker_app.dart              # BoundDockerApp 模型
│       ├── docker_app_module.dart             # DockerAppModule 抽象接口
│       └── app_module_registry.dart           # 全局微应用注册表
├── features/                                  # 宿主壳核心功能
│   ├── auth/
│   │   ├── data/
│   │   │   ├── dockge_client.dart             # 抽象接口
│   │   │   ├── dockge_rest_client.dart        # REST API 客户端
│   │   │   ├── dockge_socket_client.dart      # Socket.IO v4 兼容客户端
│   │   │   └── dockge_mock_client.dart        # Mock 客户端（用于云端测试与演示）
│   │   ├── domain/
│   │   │   └── server_node.dart               # 宿主机节点配置模型
│   │   └── presentation/
│   │       ├── auth_controller.dart           # Riverpod 登录与自动同步状态机
│   │       └── login_page.dart                # 登录与历史节点页
│   ├── desktop/
│   │   └── presentation/
│   │       ├── desktop_shell_page.dart        # 底部3 Tab宿主框架
│   │       ├── apps_desktop_tab.dart          # 类飞牛OS 应用桌面页
│   │       ├── stacks_manage_tab.dart         # 容器/Stack 列表与启停页
│   │       └── host_settings_tab.dart         # 宿主设置（节点/外观/退出登录）
│   └── generic_docker/
│       └── presentation/
│           ├── generic_docker_page.dart       # 未适配项目的通用面板
│           └── in_app_webview_page.dart       # 统一内置 WebView 容器
└── modules/                                   # 可扩展 Docker 原生业务模块
    └── mediary_scout/
        ├── mediary_scout_module.dart          # 实现 DockerAppModule 接口
        ├── data/
        │   ├── scout_api_client.dart          # 封装 Agent API + Web REST API
        │   ├── scout_mock_client.dart         # 巡影 Mock 数据源
        │   └── models/
        │       ├── scout_search_item.dart
        │       ├── scout_library_item.dart
        │       ├── scout_activity.dart
        │       └── scout_config.dart
        └── presentation/
            ├── scout_providers.dart           # 模块级 Riverpod Providers
            ├── scout_shell_page.dart          # 5 Tab 巡影主框架 + 网盘切换器
            ├── tabs/
            │   ├── scout_search_tab.dart
            │   ├── scout_library_tab.dart
            │   ├── scout_activity_tab.dart
            │   ├── scout_notifications_tab.dart
            │   └── scout_settings_tab.dart
            └── widgets/
                ├── media_poster_card.dart
                ├── season_picker_sheet.dart
                ├── drive_qr_bind_dialog.dart
                └── scout_media_detail_page.dart
test/
├── dockge_sync_test.dart                      # 节点登录、同步与模块匹配单元测试
├── mediary_scout_api_test.dart                # 巡影 API 模型解析与异常处理测试
└── widget_smoke_test.dart                     # 登录→桌面→进入巡影面板全链路 Widget 测试
```

---

## 8. 分阶段开发任务与验收标准（Codex Cloud 执行清单）

请按以下 **4 个 Phase** 顺序推进开发，每个 Phase 完成后必须运行 `flutter analyze` 和 `flutter test` 确保零报错：

### Phase 1：工程初始化、设计系统与插件化骨架
- [ ] 初始化 Flutter 工程并配置 `pubspec.yaml` 依赖。
- [ ] 实现 `app_colors.dart`、`app_theme.dart`（完整浅色/深色双主题，飞牛OS 风格卡片/圆角/状态色）。
- [ ] 实现 `BoundDockerApp`、`DockerAppModule`、`AppModuleRegistry` 与 `go_router` 路由。
- [ ] **验收**：`flutter analyze` 0 issues。

### Phase 2：Dockge 控制面登录、同步与类飞牛应用桌面
- [ ] 实现 `DockgeRestClient`、`DockgeSocketClient`（Socket.IO v4）与 `DockgeMockClient`。
- [ ] 实现登录逻辑：支持 REST 优先、自动降级 Socket.IO；登录成功后自动同步所有 Stack、状态与端口，并持久化节点与 JWT。
- [ ] 实现 `LoginPage`（含 2FA 弹窗、最近节点、Mock 演示模式入口）。
- [ ] 实现 `DesktopShellPage`、`AppsDesktopTab`（宿主机状态卡 + 原生应用区 + 全部 Docker 服务 3 列宫格 + 长按手动绑定/改端口）、`StacksManageTab`、`HostSettingsTab`。
- [ ] 实现 `GenericDockerPage` 与 `InAppWebViewPage`。
- [ ] **验收**：在 Mock 模式下可完成登录 → 桌面展示 `mediary-scout`（原生）及若干通用容器 → 切换深浅主题 → 打开通用容器面板。

### Phase 3：首个原生模块 `mediary-scout`（巡影）开发
- [ ] 实现 `MediaryScoutModule` 并注册至 `AppModuleRegistry`。
- [ ] 实现 `ScoutApiClient`（完整覆盖 6.2 节全部 Agent API、Web REST API 及 4 大网盘扫码状态机）与 `ScoutMockClient`。
- [ ] 实现 `ScoutShellPage`（顶部返回桌面 + 多网盘切换器 + 打开 WebUI）及 5 个核心 Tab：
  - `ScoutSearchTab`（TMDB/AniList 切换、电影/剧集筛选、选季 BottomSheet、409 歧义选择）
  - `ScoutLibraryTab`（本地搜索、分类与缺集筛选、网格/列表切换、作品详情页）
  - `ScoutActivityTab`（3 秒定时轮询、生命周期暂停、进度条与实时步骤文案、取消与重试）
  - `ScoutNotificationsTab`（按日分组、未读红点与一键已读）
  - `ScoutSettingsTab`（Token/Cookie 鉴权配置、网盘扫码弹窗、画质/语言偏好、立即巡检、元数据健康灯、高级 WebView 兜底）
- [ ] **验收**：在 Mock 模式下 5 个 Tab 交互、选季弹窗、详情页、扫码弹窗均无溢出与报错；真实 HTTP Client 所有 JSON 解析均有容错处理（空值安全）。

### Phase 4：健壮性打磨与自动化测试
- [ ] 完善网络异常处理（超时、连接拒绝、401 Token 失效、404 未开启 Agent API、自签名证书/明文 HTTP Android `usesCleartextTraffic="true"` 与 iOS `NSAllowsArbitraryLoads` 局域网配置）。
- [ ] 编写并跑通 `test/` 下的单元测试与全链路 Widget 测试。
- [ ] **验收**：`flutter analyze` 0 warnings/errors，`flutter test` 100% 通过。

---

## 9. Mock 调试模式与自动化测试要求

由于云端开发阶段无法连接用户的本地局域网 NAS，**Mock 模式是一等公民**：
1. `DockgeMockClient` 需内置 1 个模拟宿主机（`HomeLab-NAS · 192.168.1.10:5001`）和 6 个模拟 Docker Stack，其中必须包含：
   - `mediary-scout`（运行中，端口 `3000`，自动匹配 `MediaryScoutModule`）
   - `alist`（运行中，端口 `5244`）、`qbittorrent`（运行中，端口 `8080`）、`nginx-proxy`（运行中，端口 `81`）、`grafana`（已停止，端口 `3001`）、`homepage`（运行中，端口 `3002`）。
2. `ScoutMockClient` 需内置完整的模拟 TMDB/AniList 搜索结果、含缺集状态的媒体库数据、带实时进度的活动任务、按天分组的通知日报以及 2 块模拟网盘（115 网盘 + 夸克网盘），以便测试工作区切换。
3. **局域网网络权限配置（切勿遗漏）**：
   - Android (`android/app/src/main/AndroidManifest.xml`)：添加 `INTERNET`、`ACCESS_NETWORK_STATE` 权限，并在 `<application>` 上配置 `android:usesCleartextTraffic="true"` 以支持局域网 HTTP 访问。
   - iOS (`ios/Runner/Info.plist`)：配置 `NSAppTransportSecurity` 允许局域网 HTTP 请求及 `NSLocalNetworkUsageDescription` 本地网络访问说明。
