ARCHS = armv7 arm64
TARGET := iphone:clang:10.3:10.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = KKPHIMLite
KKPHIMLite_FILES = main.m AppDelegate.m
KKPHIMLite_FRAMEWORKS = UIKit Foundation CoreGraphics WebKit AVKit AVFoundation
KKPHIMLite_LIBRARIES = objc
KKPHIMLite_CFLAGS = -fobjc-arc -fno-modules -Wno-deprecated-module-dot-map -Wno-error
KKPHIMLite_LDFLAGS = -Wl,-ld_classic

include $(THEOS_MAKE_PATH)/application.mk
