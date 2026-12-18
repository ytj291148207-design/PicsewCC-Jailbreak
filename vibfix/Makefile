ARCHS = arm64
TARGET := iphone:clang:16.5:15.0
include $(THEOS)/makefiles/common.mk
TWEAK_NAME = PicsewVibFix
PicsewVibFix_FILES = Tweak.xm
PicsewVibFix_FRAMEWORKS = UIKit AudioToolbox QuartzCore
PicsewVibFix_LDFLAGS = -Wl,-undefined,dynamic_lookup
include $(THEOS_MAKE_PATH)/tweak.mk
