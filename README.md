# Picsew-cc模块 1.0.0

面向 iOS 15–17.3.1、CCSupport。

## 功能

- 点击控制中心 **Picsew-cc模块**：第一次震动 = 开始录制；
- 再次点击模块：第二次震动 = 停止录制并恢复关闭状态；
- 不再包含无触摸自动停止功能；
- 直接启动 Picsew 广播扩展 `com.sugarmo.ScrollClip.ScreenRecording`，不弹系统 App 选择面板；
- 录制结束后等待 Picsew 弹窗，在 Picsew 中查看长截图。

## 图标与大小

- 磁贴使用透明 Picsew P 标志；
- 设置 → 控制中心 → Picsew-cc模块右侧箭头：
  - 拖动“磁贴图标大小”滑杆，实时刷新，无需 Respring；
  - “用 Filza 打开图标素材目录”会动态解析当前 `.jbroot-XXXX`；
  - 目录为 `<当前 jbroot>/Library/ControlCenter/Bundles/PicsewCC.bundle/CustomIcons`；
  - 支持 `Icon@3x.png`（144×144）、`Icon@2x.png`（96×96）、`Glyph@3x.png` 等透明素材；
  - 替换素材后返回设置页或点“刷新磁贴图标”即可刷新。

## 安装

卸载旧版 `com.minis.picsewcc`，Respring，安装对应包（roothide 用 roothide 包），再 Respring。

直接启动广播使用 ReplayKit 私有接口；停止接口依赖私有 ReplayKit，仍需真机验证。