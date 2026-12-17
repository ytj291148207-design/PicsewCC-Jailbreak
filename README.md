# PicsewCC（全自动实验版）

面向 iOS 15–17.3.1 的 Theos/CCSupport 源码原型，目标为 rootful / rootless。点击 CC 模块后尝试弹出系统 ReplayKit 广播选择器，自动选择 Picsew 并点选“开始录制”；监测到触摸事件后重置可配置的无触摸计时，超时后请求 ReplayKit 停止系统广播。

## 安全模式崩溃修复（0.1.1）

收到一份 iOS 16.3.1 SpringBoard IPS。主线程栈明确经过 `PicsewIdle.dylib` 的 `UIApplication sendEvent:` hook，并在 CoreFoundation `CFNotificationCenterPostNotification` 里崩溃（SIGBUS / 无效通知对象）。0.1.1 把跨进程触摸事件发布和订阅改为 `notify_post` / `notify_register_dispatch`，不再从 SpringBoard 的每个触摸事件路径调用 CF Darwin notification API。该补丁基于崩溃栈定位，仍需真机重新验证。

**若手机目前仍在安全模式：先在越狱环境中卸载旧版 PicsewCC；若暂时无法打开包管理器，用 Filza/SSH 删除或重命名 `/var/jb/Library/MobileSubstrate/DynamicLibraries/PicsewIdle.dylib` 及同目录 `PicsewIdle.plist` 后重启 SpringBoard。不要继续运行 0.1.0。**

## 重要：当前状态/限制

这是**未经真机验证的研究型原型，不是已确认可稳定运行的插件**。当前聊天环境是 iSH/Alpine，没有 Theos 或 iOS SDK，无法在本地构建；GitHub Actions 已成功生成 rootless 与 roothide 两份 deb，但尚未在目标设备安装验证。

- Picsew 官方文档规定的流程是 Control Center → 长按“录屏”→ 选择 Picsew →“开始录制”；Picsew 的“自动结束”是长截图正确结束的重要机制。该模块尝试自动化系统选择器 UI，不代表 ReplayKit 保证可以无确认静默广播。系统控制器可能拒绝程序化触发，私有 UI 层级/文案各版本会变。
- 用户的实际 Broadcast Upload Extension bundle ID 尚未从 IPA 核实；代码不预设 extension，只能尝试用系统 picker 手动行选择自动化。
- `UIApplication.sendEvent:` 只能观测 UIKit 触摸，无法保证覆盖所有触摸/硬件输入；当前 tweak 通过类过滤器注入存在 `UIApplication` 类的应用进程来合并触摸事件。这个过滤策略可能加载范围过广，兼容性与性能需要验证。
- 停止广播使用私有 ReplayKit XPC (`com.apple.replayd`, `stopSystemBroadcastWithHandler:`)，SpringBoard/tweak 是否有相应服务权限以及该服务名/签名在每个 OS 版本是否一致，需真机验证；失败不能保证停录。Picsew 自带的自动结束应始终保留开启，作为回退。
- UI 自动化基于私有系统面板内容层级和中文/英文标签，无法保证不同 iOS 语言或 15–17.3.1 每版均能自动选择。面板里的点按将由系统显示录屏提示。
- 系统广播的普通确认流程可能显示系统倒计时；本原型在自动触发“开始录制”后立即开启无触摸监测，但“开始动作”是否能绕过系统倒计时及实际录制起点必须在真机校准。
- iOS 15–17.3.1、rootful/rootless、Dopamine/palera1n 要分别验证。未知广播扩展 ID、设备/越狱类型和最低 target 不等于已验证兼容。

## 结构

- `PicsewCC.m`：CCSupport toggle module、系统广播 picker 的尝试性自动化、无触摸 timer 与 ReplayKit XPC stop。
- `Tweak.xm`：`UIApplication.sendEvent:` 触摸计时信号；当前 filter 以 `UIApplication` class 匹配所有 UIKit 进程。
- `Resources/Info.plist`：模块注册与一格尺寸。
- `Headers/ControlCenterUIKit`：CCSupportTemplates 的私有头文件副本。
- 无触摸停止秒数：默认 8 秒，扩展模块后滑杆 1–120 秒。运行中调整是否立即生效需现场验证。

## GitHub Actions 构建 rootless 与 roothide

工程内含 `.github/workflows/build.yml`。将整个 `picsewcc/` 目录上传到你自己的 GitHub 仓库（`.github` 目录必须一并上传），提交并推送后，GitHub → **Actions** 会并行生成两份 artifact：`PicsewCC-rootless.deb` 与 `PicsewCC-roothide.deb`。也可在 Actions 手动运行 `Build jailbreak packages`；推送 `v*` 标签会另建 GitHub Release 并附上两份 deb。

CI 使用 `roothide/theos` 安装脚本及 iOS SDK；`THEOS_PACKAGE_SCHEME=rootless` 产出标准 rootless 包，`THEOS_PACKAGE_SCHEME=roothide` 产出面向 roothide Bootstrap 的包。两者不是同一种包，不能互换安装。roothide Theos 会覆盖包架构为 arm64e，rootless 包架构为 arm64；代码的 iOS arm64/arm64e slices 与包架构字段是不同概念。

在 GitHub 仓库页面：上传/推送源码 → **Actions** → 选择运行记录 → 下载对应 artifact。CI 仅负责编译打包，不会自动把包安装到手机，也不代表插件功能已经真机验证。

## 手动构建

在 Linux/macOS 构建机安装 roothide Theos 及 iOS SDK 后，运行：

```sh
./build.sh
```

脚本分别构建 rootless 与 roothide，并将输出放在 `dist/`。每次切换 scheme 前都执行 `make clean`。仅在自己的测试机验证对应包；rootless 路径以 `/var/jb/Library/ControlCenter/Bundles/` 与 `/var/jb/Library/MobileSubstrate/DynamicLibraries/` 为例，roothide 使用动态 jbroot，不应将 `/var/jb` 当成真实安装根目录。先只在测试机安装；遇到 SpringBoard 安全模式或卡启动时通过越狱环境移除包。

## 建议真机验证顺序

1. 确认 iOS 精确版本、越狱工具/版本、rootful/rootless，以及 Picsew IPA 里 `PlugIns/*.appex/Info.plist` 的扩展 bundle ID。
2. 先只验证 CC 模块被 CCSupport 发现/显示。
3. 验证系统广播 picker 是否弹出、Picsew 是否被预选、界面是否需要手动确认；一旦开始广播，观察是否真的触发 Picsew 滚动截图接收状态。
4. 再验证超时停止能否结束广播及 Picsew 是否生成长图；先用 30 秒，保留 Picsew 自带自动结束。
5. 系统升级后重测；异常时卸载模块，不要依赖原型处理隐私敏感录屏。

参考： [Picsew 滚动截图官方指南](https://docs.picsew.app/zh-hans/getting-started/extensions/scrolling-capture/)、[CCSupportTemplates](https://github.com/opa334/CCSupportTemplates)、[Theos rootless 文档](https://theos.dev/docs/rootless)。
