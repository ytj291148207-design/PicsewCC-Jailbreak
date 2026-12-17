ARCHS = arm64 arm64e
TARGET := iphone:clang:16.5:15.0
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = PicsewCC
PicsewCC_FILES = PicsewCC.m
PicsewCC_RESOURCE_FILES = Resources/SettingsIcon@2x.png Resources/SettingsIcon@3x.png
PicsewCC_CFLAGS = -fobjc-arc -I./Headers
PicsewCC_PRIVATE_FRAMEWORKS = ControlCenterUIKit
PicsewCC_FRAMEWORKS = UIKit ReplayKit QuartzCore
PicsewCC_INSTALL_PATH = /Library/ControlCenter/Bundles

TWEAK_NAME = PicsewIdle
PicsewIdle_FILES = Tweak.xm
PicsewIdle_CFLAGS = -fobjc-arc
PicsewIdle_FRAMEWORKS = UIKit QuartzCore

include $(THEOS_MAKE_PATH)/bundle.mk
include $(THEOS_MAKE_PATH)/tweak.mk
