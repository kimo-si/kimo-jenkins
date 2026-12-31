<p align="center">
  <img src="Sources/KimoJenkins/JenkinsLogo.png" width="64" alt="Jenkins 标志">
</p>

<h1 align="center">Kimo Jenkins</h1>

<p align="center">
  在 Mac 菜单栏里选分支、发起构建，点开项目就能看实时日志。
</p>

<p align="center">
  <strong>macOS 14+</strong> · 自定义 Jenkins 地址 · 支持离线演示
</p>

![Kimo Jenkins 主窗口，左侧显示多个项目的构建状态，右侧展示分支、构建阶段和带行号的实时日志](docs/screenshots/workspace.png)

Kimo Jenkins 是一款原生 macOS Jenkins 客户端。你可以把常用项目加到收藏，随时查看哪些任务还在运行。构建失败时，从历史记录点进对应的日志，就能查到出错的步骤和上下文。

## 下载与安装

从 [GitHub Releases](https://github.com/kimo-si/kimo-jenkins/releases/latest) 下载 macOS 通用版 ZIP，解压后将 **Kimo Jenkins.app** 拖到「应用程序」。支持 macOS 14 及以上的 Apple Silicon 和 Intel Mac。

发布包采用临时签名，未经 Apple 公证。若 macOS 阻止打开，可以按下方步骤从源码构建。首次启动选择「体验离线演示」，无需配置服务器。

## 先试一次构建

在装有 Xcode 和 Swift 6 工具链的 Mac 上，打开终端，进入项目根目录运行：

```sh
KIMO_SIGN_IDENTITY=- ./app.sh demo
```

这条命令会用临时签名构建并打开应用。**离线演示无需 Jenkins 账号，不会访问真实服务器或读取钥匙串。** 下方构建示例均使用演示数据。

1. 选中「组件库」，点击右上角的分支名，切换到 `origin/dev`。
2. 点击「构建」，观察日志如何随进度更新。向上滚动会暂停自动跟随，方便阅读之前的输出。
3. 切到「集成测试」，点击日志底部的错误计数，定位到依赖解析失败的那一行。

## 在菜单栏跟进任务

关闭主窗口后，Kimo Jenkins 会留在菜单栏。点击 Jenkins 图标就能看到正在构建的任务和收藏的项目。下拉菜单可以切换分支，点击项目名可以回到主窗口查看日志。

<p align="center">
  <img src="docs/screenshots/menu.png" width="416" alt="菜单栏构建台，显示一项运行中的任务、两个收藏项目和各自的分支选择器">
</p>

如果只想知道构建何时结束，可以在「设置」中开启「自己发起的构建结束时通知我」。

## 从失败记录找到出错的那一行

打开「构建历史」，可以查看最近 30 次构建中已结束任务的成功率和平均耗时。下图中，失败的是 `origin/dev` 分支的 **#126**。点击这条记录就能查看当时的日志。「使用此分支」只会切换选择，方便你先核对再重新构建。

![深色模式下的构建历史，四次构建中有一次失败，列表显示每次构建的分支、提交信息和耗时](docs/screenshots/history.png)

- 点击「拉取代码」「构建镜像」等阶段，跳到对应的日志位置。阶段由日志内容推断，进度百分比按 Jenkins 预计耗时估算。
- 按 ⌘F 搜索，按 ⌘G 跳到下一处，按 ⇧⌘G 回到上一处。勾选「仅匹配」可以隐藏无关行，保留原始行号。
- 复制按钮只复制当前可见的日志。分享前请先检查是否包含令牌、内部地址或其他敏感信息。

## 连接自己的 Jenkins

1. 退出演示，按 ⌘, 打开「设置 → 连接与账号」。填写 Jenkins 首页地址，包括端口和部署路径，例如 `https://ci.example.com:8443/jenkins`。
2. 输入用户名和个人 API Token，点击「验证并保存」。应用验证身份后，将账号和令牌存入本机钥匙串。建议使用 HTTPS。HTTP 会明文传输凭证，应用会在验证前要求确认。部分 HTTP 地址可能被 macOS 拦截。
3. 按 ⌘N 粘贴同一服务器的项目主页地址，例如 `https://ci.example.com:8443/jenkins/job/mobile/job/app/`。支持根目录项目、多层文件夹和带 `/view/` 的链接。
4. 首次构建前，点击分支名选择目标分支。侧边栏和菜单栏构建台会显示当前服务器。按 ⌘K 可以搜索项目、切换分支或查看历史。

![连接与账号设置，依次填写 Jenkins 服务器地址、用户名和 API Token](docs/screenshots/settings.png)

**切换服务器**时，在设置中修改地址并重新输入对应的令牌。应用一次连接一台服务器，按完整地址分别保留项目、收藏、分支和任务进度。验证失败会保留原连接。断开连接只移除当前服务器的本机凭证，服务器上的任务仍会继续。

**分支选择和构建**依赖 Jenkins Git Parameter 插件，参数名需为 `branch`。其他参数沿用 Jenkins 默认值。

> [!WARNING]
> 正式模式下，点击「构建」、点击菜单栏播放按钮或在命令面板选中项目后按 ⌘↩，都会直接向 Jenkins 提交任务。请先核对服务器、项目和分支。提交结果不明确时，先刷新历史，避免重复构建。停止操作可能影响其他人的任务，请核对编号和触发人。

<details>
<summary><strong>连接与构建常见问题</strong></summary>

- **遇到 401 或 403** 时，先检查网络连接、用户名、API Token 和项目权限。验证账号成功后，仍需具备目标项目的访问权限。
- **重启后如何继续跟踪？** 应用会保存已获取的队列号和构建编号，重启时据此恢复跟踪。日志仅在内存中显示，过大的日志可能占用较多内存。
- **为什么成功的构建也有错误行？** 错误计数来自日志关键词，重试成功后仍可能保留之前的报错。构建结果以 Jenkins 为准，应用不会检查部署后的服务是否就绪。

</details>

<details>
<summary><strong>从源码构建、测试与签名</strong></summary>

项目使用 Swift Package Manager，无第三方依赖。可以用 Xcode 打开 [Package.swift](Package.swift)，也可以在项目根目录运行以下命令。

| 命令 | 用途 |
| --- | --- |
| `./app.sh test` | 运行本地测试，无需连接 Jenkins |
| `./app.sh build` | 生成 `dist/Kimo Jenkins.app` |
| `./app.sh run` | 构建并启动正式模式 |
| `./app.sh demo` | 构建并启动离线演示 |

[构建脚本](app.sh)默认使用本机 Apple Development 证书。若有多个开发者账号，可用 `KIMO_SIGN_IDENTITY` 指定证书指纹。没有证书时，可在命令前加 `KIMO_SIGN_IDENTITY=-` 使用临时签名。脚本未进行 Developer ID 签名或公证。

临时签名重建、签名身份变更或钥匙串锁定后，应用可能需要重新授权。点击「授权并连接已保存的账号」，核对系统提示中的应用后再授权。取消授权会保留已保存的凭证。

</details>

## 图标署名

[Jenkins 标志](https://www.jenkins.io/artwork/)由 Frontside 设计。应用图标在原图上增加了 macOS 圆角底板，菜单栏使用等比缩放的原图。原图与改编图标均采用 [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) 许可。
