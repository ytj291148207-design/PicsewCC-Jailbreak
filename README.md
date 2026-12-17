# PicsewCC 0.4.9

面向 iOS 15–17.3.1、CCSupport 的 Picsew 控制中心启动模块。

## 本次重点修复

对比你提供的可正常显示的 CCLightTime roothide deb 后，发现它使用：

- `-Wl,-fixup_chains`；
- arm64 + arm64e 通用模块；
- roothide 专用 `@loader_path/.jbroot/...` install_name；
- 不把 ControlCenterUIKit 作为链接依赖拖进模块。

0.4.9 按这个方式构建：macOS-15 runner、chained fixups、arm64/arm64e rootless bundle，再重打 roothide deb。此前 Linux arm64-only/旧 ABI 方案可能导致模块在设置中出现、但 Control Center 实例加载不成功。

模块不使用全局触摸 hook、不调用 replayd 私有停止、不扫描系统窗口。点击模块后尝试打开标准 ReplayKit picker，由用户选择 Picsew 并确认；结束依靠 Picsew Auto End。

## 安装

先卸载旧版 `com.minis.picsewcc`，Respring，再安装匹配包。你的设备是 roothide，使用 `PicsewCC-0.4.9-roothide.deb`。安装后再次 Respring；若设置中已有旧 Picsew 项，移除后重新添加。

0.4.9 是针对模块加载路径和 chained fixups 的新构建，仍需真机验证。
