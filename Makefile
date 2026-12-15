TARGET := iphone:clang:latest:14.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DTok
DTok_FILES = Tweak.m
DTok_FRAMEWORKS = UIKit Foundation CoreText Photos AVFoundation
DTok_CFLAGS = -fobjc-arc -fno-threadsafe-statics
DTok_LDFLAGS = -lc++
DTok_USE_SUBSTRATE = 0

include $(THEOS_MAKE_PATH)/tweak.mk
