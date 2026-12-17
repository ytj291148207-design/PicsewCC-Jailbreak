# PicsewCC 0.4.0 — 安全重写版

面向 iOS 15–17.3.1、CCSupport 的精简控制中心模块。

## 目标流程

1. 在控制中心点击 **Picsew 长截图**；
2. 模块尝试打开 Apple 原生 ReplayKit 广播选择器；
3. 在系统面板选择 **Picsew**，点 **开始录制/开始直播**；
4. 按 Picsew 的滚动截图流程操作，之后在 Picsew 查看长截图。

ReplayKit 系统 picker 需要用户选择服务并确认；本模块不绕过系统授权。

## 0.4.0 重写内容

用户上传的 23:57 SpringBoard 崩溃日志发生在 CCSupport 加载模块 bundle 时：`dyld → objc runtime readClass`，故障寄存器指向 `PCWReplayKitContentViewController`。此前自定义 `UIViewController <CCUIContentModuleContentViewController>` 在设备上触发 Objective-C runtime SIGBUS。0.4.0 推倒重做为 `CCUIToggleModule` stock 子类，移除自定义 CC 协议与内容视图控制器。

同时保留安全边界：
- 不构建 `PicsewIdle.dylib` 或任何全局 `UIApplication sendEvent:` hook；
- 不调用 CF Darwin/notify 跨进程触摸通知；
- 不扫描系统面板或模拟触摸；
- 不调用 `replayd` 私有停止接口；
- 安装脚本只清理旧版 PicsewIdle 文件。

## 无触摸自动结束

本版本不实现系统级“无触摸 N 秒停广播”，因为这需要覆盖 SpringBoard/其他 App 的全局输入事件；之前对应 hook 已造成安全模式。Picsew 自带 Auto End：滚动到底并松手后，页面保持静止到 Picsew 设置的等待时间，会结束滚动截图。需在 Picsew 中开启并调整。

## 安装

这是结构重写版本。先在 Sileo/Zebra 卸载旧 `com.minis.picsewcc`，然后 Respring，再安装匹配越狱类型的 0.4.0 包。roothide Bootstrap 使用 roothide 包；Dopamine/rootless 使用 rootless 包。卸载旧包后先 Respring，再装新版，确保旧 dylib 已从 SpringBoard 卸载。

若模块不显示，确认 CCSupport (`com.opa334.ccsupport`) 已安装，Respring，然后到“设置 → 控制中心 → 添加控制”查找 **Picsew 长截图**。0.4.0 需要真机测试；CI 编译成功不代表目标设备已验证。

## 构建

GitHub Actions 构建两种包：
- rootless：架构 `iphoneos-arm64`；
- roothide：架构 `iphoneos-arm64e`。

工程含 `.github/workflows/build.yml`。CI 只编译，不会自动安装。
