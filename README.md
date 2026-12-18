# Picsew-cc模块 1.0.2

面向 iOS 15–17.3.1、CCSupport。

## 功能

- 第一次点击模块：2 秒后启动 Picsew 广播，第一次震动代表开始录制；
- 再次点击模块：停止广播，第二次震动代表停止；
- 停止后磁贴恢复关闭状态；
- 不再包含“无触摸自动停止”；
- 直接使用 Picsew 广播扩展 `com.sugarmo.ScrollClip.ScreenRecording`，不弹系统 App 选择面板；
- 录制结束后等待 Picsew 弹窗，在 Picsew 查看长截图。

## 磁贴

- 使用自定义 `CCUIContentModule` + `CCUIContentModuleContentViewController`，磁贴内容由模块自己的 `UIButton` 和居中的 `UIImageView` 控制，不再依赖系统开关模块对图标位置的排版。
- 设置 → 控制中心 → Picsew-cc模块右侧箭头：
  - 图标大小滑杆（8–48 pt），实时刷新，不必 Respring；
  - 用 Filza 打开当前 `.jbroot-XXXX` 内的素材目录；
  - 刷新磁贴图标按钮。
- 素材目录：
  `<当前 jbroot>/Library/ControlCenter/Bundles/PicsewCC.bundle/CustomIcons`
- 支持透明 `Icon@3x.png`（144×144）、`Icon@2x.png`（96×96）、`Glyph@3x.png` 等。放入后返回设置页或点刷新即可生效。

## 安装

卸载旧版 `com.minis.picsewcc`，Respring，安装对应包（roothide 用 roothide 包），再 Respring。

直接启动广播与停止广播使用 ReplayKit 私有接口，仍未在目标设备做完整验证。