# Match the known-working iOS 16/17 CC module build: chained fixups,
# explicit resources, and no ControlCenterUIKit link dependency.
export THEOS_PACKAGE_DIR = build
ARCHS = arm64 arm64e
TARGET := iphone:clang:16.5:15.0
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = PicsewCC
PicsewCC_BUNDLE_EXTENSION = bundle
PicsewCC_FILES = PicsewCC.m
PicsewCC_RESOURCE_DIRS = Resources
PicsewCC_CFLAGS = -fobjc-arc
PicsewCC_FRAMEWORKS = UIKit CoreGraphics QuartzCore
PicsewCC_INSTALL_PATH = /Library/ControlCenter/Bundles
PicsewCC_LDFLAGS = -Wl,-fixup_chains

include $(THEOS_MAKE_PATH)/bundle.mk
