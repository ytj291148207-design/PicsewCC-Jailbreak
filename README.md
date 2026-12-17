# PicsewCC 安全简化版

这是一个面向 iOS 15–17.3.1、CCSupport 的最小控制中心模块。

## 实际流程

1. 在控制中心点击 **Picsew 长截图**；
2. 模块尝试打开 iOS 标准 ReplayKit 广播选择器；这是系统 UI 的程序化触发，需在目标设备确认 picker 正常弹出；
3. 选择 **Picsew**；
4. 点击系统的 **开始录制/开始直播**；
5. 按照 Picsew 的滚动截图流程滚动页面；
6. 在 Picsew 中查看生成的长截图。

本版本只负责打开标准 ReplayKit 选择器，不再自动扫描系统窗口、不自动点击 Picsew 行、不调用 `replayd` 私有停止接口。

## 为什么不再用全局触摸 hook

之前版本为判断“屏幕无触摸”而向 SpringBoard 注入 `UIApplication sendEvent:`，并使用 Darwin CF 通知跨进程传递触摸事件。用户上传的 iOS 16.3.1 崩溃日志已经证明该路径可能让 SpringBoard 进入安全模式。

当前安全版已移除：

- `PicsewIdle.dylib`；
- `Tweak.xm` 全局触摸 hook；
- `CFNotificationCenterPostNotification` 触摸通知；
- `notify_post`/`notify_register_dispatch` 触摸计时；
- `com.apple.replayd` 私有停止广播调用；
- 系统广播面板的私有 UI 自动点击。

因此，当前包不会因为 PicsewCC 自己监测触摸而干扰 SpringBoard。

## 自动结束与自定义秒数

Picsew 官方已经提供“自动结束”：滚动到目标位置后松手，页面保持静止达到 Picsew 设置中的等待时间，就会结束滚动截图。请在 Picsew 设置中开启并调整这个等待时间。

控制中心模块无法在不注入全局输入事件的情况下可靠知道“整个屏幕没有触摸”。因此安全版不再提供一个看起来可以工作、实际可能导致 SpringBoard 崩溃的自定义滑杆。若必须由模块控制秒数，需要 Picsew 广播扩展 ID 和设备上经过验证的输入/广播停止接口，不能只靠通用 iOS 私有 API 猜测。

## 安装升级

0.3.0 是安全架构版本。升级前必须先卸载旧版 `com.minis.picsewcc`，尤其是 0.1.0/0.1.1/0.1.2，然后 Respring，再安装对应包。包内的 `preinst` 也会尝试删除旧的 `PicsewIdle.dylib` 和 plist，但已经加载到 SpringBoard 的旧 dylib 需要 Respring 才会真正退出。

必须安装 CCSupport（包标识 `com.opa334.ccsupport`）。安装后到：

```text
设置 → 控制中心 → 添加控制 → Picsew 长截图
```

如果没有出现，先确认已安装正确架构的包、卸载旧包并 Respring；不要在安全模式中重复安装旧版本。

## 构建产物

GitHub Actions 会构建两个包：

- `THEOS_PACKAGE_SCHEME=rootless`：`iphoneos-arm64`，用于 Dopamine 等 rootless 环境；
- `THEOS_PACKAGE_SCHEME=roothide`：`iphoneos-arm64e`，用于 roothide Bootstrap 环境。

CI 只负责编译，未代替真机功能验证。