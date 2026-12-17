# Linux Theos cannot emit the current macOS-only arm64e ABI. Build arm64 slices only
# while keeping roothide package metadata; verify on the target device before release.
ARCHS = arm64
TARGET := iphone:clang:16.5:15.0
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = PicsewCC
PicsewCC_FILES = PicsewCC.m
PicsewCC_RESOURCE_FILES = Resources/SettingsIcon.png Resources/SettingsIcon@2x.png Resources/SettingsIcon@3x.png Resources/Icon.png Resources/Icon@2x.png Resources/Icon@3x.png
PicsewCC_CFLAGS = -fobjc-arc
PicsewCC_PRIVATE_FRAMEWORKS = ControlCenterUIKit
PicsewCC_FRAMEWORKS = UIKit ReplayKit
PicsewCC_INSTALL_PATH = /Library/ControlCenter/Bundles

# roothide resolves bundle dylibs via the per-bundle .jbroot symlink.
# Match the install_name used by known-working roothide CC module bundles.
ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
PicsewCC_LDFLAGS += -install_name "@loader_path/.jbroot/Library/ControlCenter/Bundles/PicsewCC.bundle/PicsewCC"
endif

include $(THEOS_MAKE_PATH)/bundle.mk
