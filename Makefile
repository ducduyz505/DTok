TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DTok
DTok_FILES = Tweak.xm
DTok_FRAMEWORKS = UIKit Foundation CoreText Photos AVFoundation
DTok_CFLAGS = -fobjc-arc

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/tweak.mk 