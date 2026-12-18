# PicsewCC 0.6.0 — 直接启动 Picsew 广播

面向 iOS 15–17.3.1、CCSupport。

## 行为

1. 设置 → 控制中心 → **Picsew 长截图** 右侧箭头，设置无触摸自动停止秒数（1–120 秒，默认 8 秒）。
2. 控制中心点击 **Picsew 长截图**，模块直接调用 ReplayKit 的 `RPScreenRecorder` 私有系统广播接口。
3. 使用已核实的 Picsew 广播扩展：
   `com.sugarmo.ScrollClip.ScreenRecording`
   不再弹出系统 App 选择面板，也不自动点击系统 UI。
4. 开始广播后进入录制状态；任何 App 内的触摸重置计时器。
5. 连续设定秒数没有触摸，调用 ReplayKit 停止广播。
6. 打开 Picsew 查看长截图。

## 实现

- `PicsewCC.bundle/PicsewCC` 在 SpringBoard 内启动 `RPScreenRecorder`：
  `setupSystemBroadcastWithExtension:handler:` → `startSystemBroadcastWithHandler:`。
- `PicsewIdle.dylib` 通过 `UIApplication sendEvent:` 发布 `notify_post("com.minis.picsewcc.touch")`；模块用 `notify_register_dispatch` 重置计时器。这里的触摸通知是轻量 C API，不使用 CFNotification 对象。
- 模块和触摸 dylib 均由 macOS arm64+arm64e、chained fixups 构建；roothide 包使用 `@loader_path/.jbroot/...`。
- 停止广播优先调用 `RPScreenRecorder stopSystemBroadcastWithHandler:`，不可用时回退 `RPDaemonProxy`。

## 风险

直接启动系统广播使用了 ReplayKit 私有方法 `setupSystemBroadcastWithExtension:handler:` 和 `startSystemBroadcastWithHandler:`，未在 App Store 公开，需在目标设备验证。停止接口也依赖私有 ReplayKit 行为。若自动停止失败，请在系统录屏状态栏手动停止。该版本尚未经过完整真机流程验证。

先卸载旧版 `com.minis.picsewcc`，Respring，安装 0.6.0 对应包（roothide 用 roothide 包），再 Respring。