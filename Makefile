ARCHS = armv7 armv7s arm64
TARGET = iphone:clang:10.3:10.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = KKPHIMLite
KKPHIMLite_FILES = main.m AppDelegate.m
KKPHIMLite_FRAMEWORKS = UIKit Foundation CoreGraphics
KKPHIMLite_LIBRARIES = objc
KKKPHIMLite_LDFLAGS = -Wl,-ld_classicKPHIMLite_CFLAGS = -fobjc-arc -Wno-deprecated-module-dot-map -Wno-error

include $(THEOS_MAKE_PATH)/application.mk
