# PicsewCC 0.5.0 — 全自动实验版

面向 iOS 15–17.3.1、CCSupport。

## 使用流程

1. 在“设置 → 控制中心”点 **Picsew 长截图** 右侧箭头，设置“无触摸自动停止录屏”秒数（1–120 秒，默认 8 秒）。
2. 在控制中心点击 **Picsew 长截图** 模块。
3. 模块自动打开系统 ReplayKit 广播选择面板，自动选择 **Picsew** 行并点 **开始录制/开始直播**。
4. 系统倒计时结束后开始录屏，模块进入录制状态；任何 App 内的触摸会重置无触摸计时器。
5. 连续 `设定秒数` 没有任何触摸后，模块调用 ReplayKit 停止系统广播。
6. 录屏结束后打开 Picsew 查看滚动长截图。

## 实现说明

- 模块安装为 `Library/ControlCenter/Bundles/PicsewCC.bundle`。
- `PicsewIdle.dylib` 注入带 `UIApplication` 类的进程，只做一件事：用 `notify_post` 发出 `com.minis.picsewcc.touch`。
- 模块通过 `notify_register_dispatch` 监听触摸，并重置 NSTimer。
- 停止录屏优先查找 ReplayKit 的 `RPDaemonProxy`/私有实现并调用 `stopSystemBroadcastWithHandler:`；不可用时回退 `com.apple.replayd` 的 XPC 接口。
- 模块和 `PicsewIdle.dylib` 使用 macOS 构建的 arm64+arm64e、chained fixups；roothide 包使用 `@loader_path/.jbroot/...` 加载路径。
- 不使用 `UIApplication sendEvent:` 的跨进程 CFNotification 发布，不模拟系统触摸测试，不隐藏系统选择器。

## 风险

这是全自动实验版：自动点击系统广播面板依赖面板的界面层级和中文文案，iOS 版本或语言不同可能失败并停在系统面板；私有 `replayd` 停止接口在不同系统上签名/服务名可能不同。若自动停止失败，请按系统录屏停止方式手动结束。该版本尚未经过真机完整流程验证。

先卸载旧版 `com.minis.picsewcc`，Respring，安装 0.5.0 对应包（roothide 用 roothide 包），再 Respring。
