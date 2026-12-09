ARCHS = armv7 armv7s
TARGET = iphone:clang:10.3:10.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = VSMOVLite
VSMOVLite_FILES = main.m AppDelegate.m
VSMOVLite_FRAMEWORKS = UIKit Foundation CoreGraphics
VSMOVLite_LIBRARIES = objc
VSMOVLite_CFLAGS = -fobjc-arc -Wno-deprecated-module-dot-map -Wno-error
VSMOVLite_LDFLAGS = -Wl,-ld_classic

include $(THEOS_MAKE_PATH)/application.mk
