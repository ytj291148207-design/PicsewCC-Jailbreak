# PicsewCC 0.7.0 — 直接启动 Picsew 广播

面向 iOS 15–17.3.1、CCSupport。

## 行为

1. 设置 → 控制中心 → **Picsew 长截图** 右侧箭头，设置无触摸自动停止秒数（1–120 秒，默认 8 秒）。
2. 控制中心点击 **Picsew 长截图**。
3. 模块等待 **2 秒**后，直接调用 ReplayKit 私有接口启动 Picsew 的系统广播：
   `com.sugarmo.ScrollClip.ScreenRecording`
4. 不再弹出系统 App 选择面板，也不需要自动点击系统 UI。
5. 任何 App 内的触摸都会重置无触摸计时器；连续设定秒数没有触摸后停止广播。
6. 广播停止或启动失败时，模块恢复未选中/关闭状态。
7. 模块图标已替换为 Picsew 官方 App 图标。

## 实现

- `PicsewCC.bundle/PicsewCC` 在 SpringBoard 内启动 `RPScreenRecorder`：
  `setupSystemBroadcastWithExtension:handler:` → `startSystemBroadcastWithHandler:`。
- `PicsewIdle.dylib` 通过 `UIApplication sendEvent:` 发布 `notify_post("com.minis.picsewcc.touch")`；模块用 `notify_register_dispatch` 重置计时器。
- 模块和触摸 dylib 均由 macOS arm64+arm64e、chained fixups 构建；roothide 包使用 `@loader_path/.jbroot/...`。
- 停止广播优先调用 `RPScreenRecorder stopSystemBroadcastWithHandler:`，不可用时回退 `RPDaemonProxy`。
- 图标来自 Picsew 官方 App Store 图标并生成 1x/2x/3x 资源。

## 风险

直接启动系统广播使用 ReplayKit 私有方法，未在 App Store 公开，需在目标设备验证；若启动失败，模块会自行恢复关闭状态。停止接口依赖私有 ReplayKit 行为，若自动停止失败，请手动停止系统录屏。

先卸载旧版 `com.minis.picsewcc`，Respring，安装 0.7.0 对应包（roothide 用 roothide 包），再 Respring。