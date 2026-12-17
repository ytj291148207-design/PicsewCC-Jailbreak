ARCHS = arm64 arm64e
TARGET := iphone:clang:16.5:15.0
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = PicsewCC
PicsewCC_FILES = PicsewCC.m
PicsewCC_RESOURCE_FILES = Resources/SettingsIcon@2x.png Resources/SettingsIcon@3x.png Resources/Icon@2x.png Resources/Icon@3x.png
PicsewCC_CFLAGS = -fobjc-arc -I./Headers
PicsewCC_PRIVATE_FRAMEWORKS = ControlCenterUIKit
PicsewCC_FRAMEWORKS = UIKit ReplayKit
PicsewCC_INSTALL_PATH = /Library/ControlCenter/Bundles

include $(THEOS_MAKE_PATH)/bundle.mk
