# PicsewCC 0.8.0 — 透明磁贴 + 自定义图标

面向 iOS 15–17.3.1、CCSupport。

## 行为

1. 点击模块后等待 2 秒，模块直接调用 ReplayKit 私有接口启动 Picsew 系统广播扩展：
   `com.sugarmo.ScrollClip.ScreenRecording`
2. 不弹系统 App 选择面板；模块磁贴变成红色表示录制中。
3. 任意 App 内触摸会重置无触摸计时器；连续设定秒数无触摸后停止广播。
4. 停止、启动失败或取消后，模块磁贴恢复关闭状态。

## 图标

控制中心磁贴已改为透明 Picsew P 标志，不再显示白色方形底图。

可在设置页替换磁贴素材：

- 设置 → 控制中心 → Picsew 长截图右侧箭头 → **用 Filza 打开图标素材目录**；
- 目录：`/var/mobile/Library/Preferences/PicsewCC/`
- 推荐放入透明的 `Icon@3x.png`（144×144）和 `Icon@2x.png`（96×96）；
- 也支持 `Glyph@3x.png`、`Glyph@2x.png`、`Icon.png` 等；
- 替换后 Respring 使磁贴图标刷新。

设置页本身也包含无触摸自动停止秒数滑杆（1–120 秒，默认 8 秒）。

## 注意

直接启动广播使用 ReplayKit 私有方法，仍需真机验证；设置页控制器使用兼容桩，`PicsewIdle.dylib` 强制注入 SpringBoard 与 Preferences。安装后先卸载旧版，再 Respring。