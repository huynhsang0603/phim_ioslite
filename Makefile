ARCHS = armv7 arm64
TARGET := iphone:clang:10.3:10.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = KKPHIMLite
KKPHIMLite_FILES = main.m AppDelegate.m PlayerViewController.m
KKPHIMLite_FRAMEWORKS = UIKit Foundation CoreGraphics WebKit AVFoundation CoreMedia
KKPHIMLite_LDFLAGS = -Wl,-ld_classic -lobjc

KKPHIMLite_CFLAGS = -fobjc-arc -fno-modules -Wno-deprecated-module-dot-map


ADDITIONAL_OBJCFLAGS = -fno-modules -Wno-deprecated-module-dot-map

include $(THEOS_MAKE_PATH)/application.mk
