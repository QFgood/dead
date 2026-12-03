# DockDesk

DockDesk 是面向 Android 和 iOS 的 Flutter 应用。连接 Dockge 节点后，可查看 Linux 运行情况、打开已适配的 Docker 应用，并在统一通知中心查看系统和模块动态。巡影提供原生搜索、媒体库、活动、动态和设置。

开发规范见 [DEVELOPMENT_SPEC.md](DEVELOPMENT_SPEC.md)。

## 下载 APK

在 [GitHub Releases](https://github.com/QFgood/dead/releases) 下载与版本标签对应的 APK。大多数近年的 Android 设备可用 `arm64-v8a.apk`。不确定设备架构时选择 `universal.apk`。同一 Release 提供 `SHA256SUMS.txt`，下载后可用 `sha256sum -c SHA256SUMS.txt` 校验两个 APK。

Android 版也可从宿主「设置 → 检查更新」查看最新正式版本与更新日志，下载后由系统安装器确认。跨版本覆盖安装要求两份 APK 使用同一签名。

## 触发发版与配置正式签名

工作流使用 Java 17 和 Flutter 3.29.3 stable。手动触发入口在工作流进入 GitHub 默认分支后可用。

- 自动发版可推送 `v*` 标签，例如先运行 `git tag v0.1.0`，再运行 `git push origin v0.1.0`。标签可使用字母、数字、点、下划线和连字符。
- 手动发版可在 **Actions → Release Android APK → Run workflow** 填写 `tag_name`（默认 `v0.1.0`）和 `prerelease`（默认关闭）。已有标签会构建该标签的提交。新标签会指向所选分支或标签的提交。APK 的版本名取自标签，构建号随 Actions 运行编号递增，通用版与 ARM64 版保持一致。
- 正式签名可在 **Settings → Secrets and variables → Actions** 配置 `ANDROID_KEYSTORE_BASE64`（keystore 文件的 Base64）、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS` 和 `ANDROID_KEY_PASSWORD`。本地也可通过 `android/key.properties` 设置 `storeFile`、`storePassword`、`keyAlias` 和 `keyPassword`，其中相对 `storeFile` 路径以 `android/` 为基准。

缺少任意签名 Secret 时，工作流仍会用 Android 调试密钥生成可安装的 APK。GitHub 托管 Runner 的调试密钥可能随运行变化。需要覆盖安装和持续升级时，请使用同一套正式签名密钥。

## 运行

开发与测试使用 Flutter 3.29.3。Android 最低 API 23，iOS 最低 13.0。

```sh
flutter pub get
flutter run
```

在登录页选择 **进入 Mock 演示模式** 即可在无需 NAS 的情况下使用演示数据。模拟节点包含 6 个 Stack，桌面默认展示 Linux 图表和已绑定的巡影。通知中心包含系统告警与巡影动态，巡影初始提供 115 和夸克两个工作区。扫码时可在弹窗内模拟手机扫码和确认。启用 **高级选项** 后可演示双重验证，验证码为 `123456`。

如需在浏览器演示，运行 `flutter run -d chrome`。浏览器演示使用 Mock，真机上的局域网服务与原生 WebView 由 Android 和 iOS 应用提供。

## 连接实际服务

输入 Dockge 的 IP 或域名、协议、端口和账号。客户端优先使用规范第 5.1 节的 REST 接口，REST 不可用时走现有 Socket.IO。自签名 HTTPS 实例需要设备信任对应证书，或经由带受信证书的反向代理访问。

在巡影模块的 **设置 → Agent API Token** 中填写服务端的 `MEDIA_TRACK_AGENT_TOKEN`，以启用原生搜索、获取和库管理。需要 Web 账号时可以在同一页登录，以使用 Web 会话支持的活动操作和网盘绑定。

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

在宿主「设置 → 通知与推送」填写订阅 Topic。ntfy 地址可以由 Dockge 同步，也可手动指定。ntfy Token 按节点存入系统安全存储。Android 用户可开启后台常驻，打开「发送测试弹窗」核对系统通知权限。横幅和声音由系统通道设置控制，Android 15 的数据同步前台服务时限仍适用。iOS 在 App 被系统挂起时需要 APNs 才能持续收到推送，当前 WebSocket 接收需要 App 保持运行。

支持新版 Dockge 时，登录后会自动注册 ntfy 通道。在宿主「设置 → 通知与推送」可查看转发状态、发送本地测试弹窗，或发送全链路测试消息并检查 Dockge 是否收到回调。已发现巡影且巡影尚未配置 ntfy 时，可在「巡影设置 → 同步 DockDesk 推送通道」配置巡影的发布地址与专用 Token。
