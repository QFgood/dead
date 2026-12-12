# DockDesk

<p>
  <a href="https://github.com/QFgood/dead/releases"><img src="https://img.shields.io/github/v/release/QFgood/dead?label=Release&color=2563EB" alt="Release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3-blue" alt="GPLv3"></a>
  <img src="https://img.shields.io/badge/Flutter-3.50.1-02569B?logo=flutter&logoColor=white" alt="Flutter 3.50.1">
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20iOS-34D399" alt="Android | iOS">
</p>

**DockDesk** 是一款面向私有 NAS / Linux 服务器的原生移动端管理桌面（Flutter，Android 包名 `com.qfgood.dockdesk`）。连接局域网或公网的 Dockge 节点后，即可在手机上实时查看宿主机状态、使用已适配的自托管应用原生面板，并通过统一通知中心接收系统与模块推送。

## 核心特性

- **液态玻璃交互与 120Hz 高刷体验**
  - 集成 [`prism_ui`](https://github.com/chen08209/prism_ui) 原版液态玻璃浮动底栏（光学折射透镜 + 弹簧拖拽手感），全面适配浅色与纯黑 OLED 深色双主题，内置 5 套主题强调色预设；
  - 开启 Android 120Hz 高刷锁定与触摸输入重采样，配合 Poster 内存缓存与组件重绘隔离，列表滚动与切页丝滑跟手。
- **主机监控与多节点管理**
  - 支持局域网免密快速登录、账号密码登录与 TOTP 双重验证，可随时在多个 Dockge 节点之间切换；
  - 首页 Bento 仪表盘展示 Linux 宿主机运行状态、CPU / 内存平滑贝塞尔实时曲线与已绑定的 Docker 原生应用入口。
- **巡影（Mediary Scout）全原生面板**
  - **搜索与获取**：支持 TMDB / AniList 双元数据切换、一键获取与未上映预定；首页内置「元数据连接（TMDB / AniList）」与「API 连接（PanSou / 字幕 API / Agent API）」状态卡片，单源独立超时防拖累，支持点击重测与故障原因查看；
  - **媒体库与追剧表**：支持列表/网格双视图、按分类与状态筛选、海报共享元素转场进入详情页，内置每周追剧表；
  - **活动与动态**：实时查看获取任务队列、异常重试与系统动态。
- **统一通知中心与即时推送**
  - 登录支持内置推送的 Dockge 节点后自动建立订阅，Android 支持轻量前台保活接收系统通知，iOS 支持运行期 WebSocket 实时推送；
  - 支持一键将 Dockge 内置推送通道同步至巡影。
- **应用内更新（NAS 中转 + GitHub 直连回退）**
  - 在「设置 → 检查更新」可直接拉取最新 Release 并校验 `SHA256SUMS.txt` 覆盖安装；
  - 优先通过已连接的 Dockge NAS 中转拉取，中转不可用时自动无缝回退 GitHub 直连。

## 下载与安装

前往 [GitHub Releases](https://github.com/QFgood/dead/releases) 下载对应版本 APK：

- **大多数现代 Android 手机**：选择 `DockDesk-v*-arm64-v8a.apk`
- **不确定设备架构**：选择 `DockDesk-v*-universal.apk`
- **完整性校验**：同一 Release 提供 `SHA256SUMS.txt`，可执行 `sha256sum -c SHA256SUMS.txt` 校验

> 跨版本覆盖安装需保证两份 APK 使用同一签名密钥；已安装正式签名版后可直接在 App 内点击「检查更新」无缝覆盖升级。

## 本地开发与验证

环境要求：Flutter `3.50.1`、Dart `>=3.10.0`（Android 最低 API 24，iOS 最低 13.0）。

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

在登录页点击 **进入 Mock 演示模式**，无需连接真实 NAS 即可完整体验主机图表、巡影面板与通知中心。更多架构与接口细节见 [DEVELOPMENT_SPEC.md](DEVELOPMENT_SPEC.md)。

## 自动发版与签名配置

GitHub Actions 工作流（Java 21 + Flutter 3.50.1）支持推送 `v*` 标签自动发版或在 **Actions → Release Android APK** 手动触发。在仓库 **Settings → Secrets and variables → Actions** 配置以下 4 项即可启用正式签名：

| Secret | 说明 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | PKCS12 / JKS 密钥库文件的 Base64 编码 |
| `ANDROID_KEYSTORE_PASSWORD` | 密钥库密码 |
| `ANDROID_KEY_ALIAS` | 签名别名 |
| `ANDROID_KEY_PASSWORD` | 私钥密码 |

## 开源许可与致谢

- 本项目采用 **[GNU General Public License v3.0 (GPLv3)](LICENSE)** 协议开源。
- 底部液态玻璃导航栏依赖并使用了开源 UI 库 [prism_ui](https://github.com/chen08209/prism_ui)（GPLv3），特此致谢。
- 本项目为独立客户端项目，与上述上游 UI 库及所对接的第三方服务端（Dockge、ntfy、Mediary Scout 等）官方无隶属关系。
