# PicsewCC 0.4.8

面向 iOS 15–17.3.1、CCSupport 的 Picsew 控制中心启动模块。

## 重要修复

用户提供了一个能正常显示的 `自动锁定cc模块` roothide deb。对比后发现它的模块 Info.plist 除了基本字段，还提供了 `CFBundleIconFile`、`CFBundleIconFiles`、`CFBundleIcons`、`ModuleSize` 和 1x/2x/3x 图标资源。0.4.8 已补齐这些字段，并保持 CCSupport 已缓存的模块 ID `com.minis.picsewcc.module`。

这次设置列表中已有 Picsew 但控制中心不显示的问题，优先按模块元数据/缓存处理；不是重新添加控制的问题。

## 使用

点击控制中心中的 Picsew 长截图模块后，模块尝试打开 Apple 原生 ReplayKit 选择器；在系统面板选择 Picsew 并确认开始。之后按 Picsew 的滚动截图流程操作，在 Picsew 中查看长图。

本项目不构建 PicsewIdle，不注入 `UIApplication.sendEvent:`，不扫描其他窗口，不模拟系统触摸，不调用 `replayd` 私有停止接口。结束滚动截图依靠 Picsew 的 Auto End。

## 安装

先卸载旧版 `com.minis.picsewcc`，Respring，再安装 0.4.8。你的设备是 roothide，应安装 roothide 包。安装后再次 Respring；若设置里仍有旧 Picsew 项，移除后重新添加一次。

0.4.8 仍需真机确认，CI 编译通过不代表设备上的私有 ControlCenter 框架已经验证。
