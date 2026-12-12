# DockDesk

DockDesk 是面向 Android 和 iOS 的 Flutter 应用。连接 Dockge 节点后，可查看 Linux 运行情况、打开已适配的 Docker 应用，并在统一通知中心查看系统和模块动态。巡影提供原生搜索、媒体库、活动、动态和设置。

开发规范见 [DEVELOPMENT_SPEC.md](DEVELOPMENT_SPEC.md)。

## 下载 APK

在 [GitHub Releases](https://github.com/QFgood/dead/releases) 下载与版本标签对应的 APK。大多数近年的 Android 设备可用 `arm64-v8a.apk`。不确定设备架构时选择 `universal.apk`。同一 Release 提供 `SHA256SUMS.txt`，下载后可用 `sha256sum -c SHA256SUMS.txt` 校验两个 APK。

Android 版也可从宿主「设置 → 检查更新」查看最新正式版本与更新日志，下载后由系统安装器确认。跨版本覆盖安装要求两份 APK 使用同一签名。已登录且 Dockge 支持更新中转时，检查和 APK 下载优先通过 NAS。中转失败时自动回退到 GitHub 直连。

## 触发发版与配置正式签名

工作流使用 Java 21 和 Flutter 3.50.1 stable。手动触发入口在工作流进入 GitHub 默认分支后可用。

- 自动发版可推送 `v*` 标签，例如先运行 `git tag v0.1.0`，再运行 `git push origin v0.1.0`。标签可使用字母、数字、点、下划线和连字符。
- 手动发版可在 **Actions → Release Android APK → Run workflow** 填写 `tag_name`（默认 `v0.1.0`）和 `prerelease`（默认关闭）。已有标签会构建该标签的提交。新标签会指向所选分支或标签的提交。APK 的版本名取自标签，构建号随 Actions 运行编号递增，通用版与 ARM64 版保持一致。
- 正式签名可在 **Settings → Secrets and variables → Actions** 配置 `ANDROID_KEYSTORE_BASE64`（keystore 文件的 Base64）、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS` 和 `ANDROID_KEY_PASSWORD`。本地也可通过 `android/key.properties` 设置 `storeFile`、`storePassword`、`keyAlias` 和 `keyPassword`，其中相对 `storeFile` 路径以 `android/` 为基准。

### 一分钟配置正式签名

已有正式发版密钥时继续使用原密钥。首次配置可以运行：

```sh
keytool -genkeypair -storetype PKCS12 -keystore dockdesk-release.p12 \
  -alias dockdesk -keyalg RSA -keysize 2048 -validity 10000
base64 < dockdesk-release.p12 | tr -d '\n'
```

在 GitHub 的 **Settings → Secrets and variables → Actions** 添加四个仓库 Secret。

| Secret | 填写内容 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | 上述 Base64 命令输出 |
| `ANDROID_KEYSTORE_PASSWORD` | 生成 keystore 时输入的密码 |
| `ANDROID_KEY_ALIAS` | `dockdesk`，或已有密钥的别名 |
| `ANDROID_KEY_PASSWORD` | 私钥密码。上述 PKCS12 命令使用与 keystore 相同的密码 |

离线备份 keystore 和密码。工作流会记录 `release-keystore` 或 `debug-fallback`，并在上传前校验两种 APK 的签名证书一致。四项全空时使用调试签名，仅填写部分时构建会失败。已安装调试签名版的设备首次切换到正式签名时需要重新安装，之后持续使用同一正式密钥即可覆盖更新。

## 运行

开发与测试使用 Flutter 3.50.1。Android 最低 API 24，iOS 最低 13.0。

```sh
flutter pub get
flutter run
```

在登录页选择 **进入 Mock 演示模式** 即可在无需 NAS 的情况下使用演示数据。模拟节点包含 6 个 Stack，桌面默认展示 Linux 图表和已绑定的巡影。通知中心包含系统告警与巡影动态，巡影初始提供 115 和夸克两个工作区。扫码时可在弹窗内模拟手机扫码和确认。启用 **高级选项** 后可演示双重验证，验证码为 `123456`。

如需在浏览器演示，运行 `flutter run -d chrome`。浏览器演示使用 Mock，真机上的局域网服务与原生 WebView 由 Android 和 iOS 应用提供。

## 连接实际服务

输入 Dockge 的 IP 或域名、协议、端口和账号。客户端优先使用规范第 5.1 节的 REST 接口，REST 不可用时走现有 Socket.IO。自签名 HTTPS 实例需要设备信任对应证书，或经由带受信证书的反向代理访问。

巡影在单用户局域网直连模式下可直接使用。需要 Web 账号时，可从巡影设置登录 Web 会话。画质、语言和巡检计划在「打开完整 Web 设置页」中修改。

在 **设置 → 应用绑定与端口** 可为自定义命名的 Stack 选择原生面板，也可覆盖其端口和 URL。

### 可选的节点接口

- `GET /api/system/stats` 返回 `cpuPercent`、`cpuCores`、`loadAvg`（数值或 1／5／15 分钟负载数组）、`memoryPercent`、`memoryUsedBytes`、`memoryTotalBytes` 和 `uptimeSeconds`。接口未提供时，桌面保留节点连接信息。
- `GET /api/notifications` 返回通知数组，或包含 `notifications` 数组的对象。通知包含 `id`、`source`、`title`、`summary` 和 ISO 8601 格式的 `createdAt`，可选 `read`、`stackName` 和 `moduleId`。 `POST /api/notifications/read` 接收 `{"ids": [...]}`。统一接口未提供时，应用聚合已绑定模块的通知。左滑删除只影响当前设备的通知列表。

## 验证

```sh
flutter analyze
flutter test
```


### 即时通知

支持内置推送的 Dockge 会在手机登录后自动建立订阅。前往宿主「设置 → 通知与推送」查看连接状态、测手机系统通知，或发送同时验证订阅与 Dockge 历史的全链路测试推送。「高级调试」保留旧版节点的外部 ntfy 配置。

在「巡影设置 → 同步 DockDesk 推送通道」可让巡影直接向 Dockge 内置通道发布。Android 支持静默后台常驻，受系统前台服务时限约束。iOS 在 App 运行时可通过 WebSocket 实时接收。

## 开源许可与致谢

- 本项目（DockDesk，Android 包名 `com.qfgood.dockdesk`）采用 **[GNU General Public License v3.0 (GPLv3)](LICENSE)** 协议开源。
- 界面组件与液态玻璃底栏依赖并使用了开源 UI 库 [prism_ui](https://github.com/chen08209/prism_ui)（GPLv3），特此致谢。
- 本项目为独立客户端项目，与上述上游 UI 库及所对接的第三方服务端（Dockge、ntfy、Mediary Scout 等）官方无隶属关系。
