# PicsewCC 0.4.3 — 安全重写版

面向 iOS 15–17.3.1、CCSupport 的精简控制中心模块。

## 目标流程

1. 在控制中心点击 **Picsew 长截图**；
2. 模块尝试打开 Apple 原生 ReplayKit 广播选择器；
3. 在系统面板选择 **Picsew**，点 **开始录制/开始直播**；
4. 按 Picsew 的滚动截图流程操作，之后在 Picsew 查看长截图。

系统 picker 需要用户选择服务并确认；本模块不绕过系统授权。

## 为什么重写

用户的 SpringBoard 崩溃日志 faultingThread 38 明确处于 `com.apple.ControlCenter.ModuleInstanceManager`，调用栈是 `dyld → objc runtime readClass`，寄存器指向 `OBJC_CLASS_$_PCWReplayKitContentViewController`。0.3.0 自定义的 CC 内容视图控制器在 Objective-C runtime 加载期间崩溃。

0.4.0 已移除该自定义内容控制器和协议，只保留 stock `CCUIToggleModule`。0.4.3 进一步针对 iOS 16.3.1 arm64e 加载兼容性，模块二进制只编译 arm64 slice；roothide deb 的包架构字段仍是 arm64e。请卸载此前 PicsewCC、Respring 后再安装，确保旧 bundle 不留在内存/设置缓存中。

**这仍是基于崩溃日志的兼容性尝试，没有新 IPS 前不能保证安全模式已经解决。** 若 0.4.3 仍崩溃，请立即卸载并发送新日志；不要继续反复安装。

## 安全边界

- 不构建 `PicsewIdle.dylib` 或全局 `UIApplication sendEvent:` hook；
- 不扫描系统面板、不模拟系统触摸；
- 不调用 CF Darwin/notify 跨进程触摸通知；
- 不调用 `replayd` 私有停止接口；
- 安装脚本会尝试清理旧版 PicsewIdle 文件。

## 无触摸自动结束

本版本不实现系统级“无触摸 N 秒停广播”，因为需要全局输入事件监控，而之前对应 hook 已导致安全模式。Picsew 自带 Auto End：滚动到底并松手后，页面保持静止到 Picsew 设置的等待时间，会结束滚动截图。需在 Picsew 中开启并调整。

## 安装

先在 Sileo/Zebra 卸载旧 `com.minis.picsewcc`，Respring，再安装匹配越狱类型的 0.4.3：roothide Bootstrap 用 roothide 包，Dopamine/rootless 用 rootless 包。卸载后先 Respring，确保旧 bundle 从 SpringBoard 卸载。

若模块不显示，确认已安装 CCSupport (`com.opa334.ccsupport`)，Respring，再到“设置 → 控制中心 → 添加控制”查找 **Picsew 长截图**。

## 构建

GitHub Actions 构建 rootless (`iphoneos-arm64`) 和 roothide (`iphoneos-arm64e`) deb。0.4.3 模块二进制仅含 arm64 slice，用来避开本构建环境产生的旧 arm64e ABI；roothide 包仍由其 scheme 标记为 arm64e。CI 编译通过不等于真机运行验证。