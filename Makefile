ARCHS = armv7 armv7s
TARGET = iphone:clang:10.3:10.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = KKPHIM LITE
KKPHIMLite_FILES = main.m AppDelegate.m
KKPHIMLite_FRAMEWORKS = UIKit Foundation CoreGraphics
KKPHIMLite_LIBRARIES = objc
KKPHIMLite_CFLAGS = -fobjc-arc -Wno-deprecated-module-dot-map -Wno-error

include $(THEOS_MAKE_PATH)/application.mk
