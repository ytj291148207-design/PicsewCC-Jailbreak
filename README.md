# PicsewCC 0.9.0 — 透明图标与可调尺寸

面向 iOS 15–17.3.1、CCSupport。

## 功能

- 点击控制中心 **Picsew 长截图**：延时 2 秒后直接启动 Picsew 系统广播扩展 `com.sugarmo.ScrollClip.ScreenRecording`；
- 不弹系统 App 选择面板；
- 任意 App 内触摸重置计时，连续设定秒数无触摸后停止广播；
- 停止或失败后模块恢复关闭状态；
- 透明 Picsew P 磁贴；可在设置页调整图标尺寸、替换图标素材；
- 设置页可设置无触摸自动停止秒数（1–120 秒）和图标尺寸（8–48 pt）。

## 图标素材目录

设置页按钮“用 Filza 打开图标素材目录”会解析 roothide 的当前动态 `.jbroot-XXXX`，打开实际模块目录：

```text
<当前 jbroot>/Library/ControlCenter/Bundles/PicsewCC.bundle/CustomIcons
```

支持：

```text
Icon@3x.png（推荐 144×144 透明 PNG）
Icon@2x.png（96×96）
Glyph@3x.png / Glyph@2x.png / Icon.png
```

替换后 Respring。图标尺寸由设置页滑杆控制，修改后 Respring 生效。

## 注意

直接启动广播使用 ReplayKit 私有方法，需目标设备验证；停止接口依赖私有 ReplayKit。设置页兼容桩和 Preferences 注入已保留。安装前卸载旧版，再 Respring。