ARCHS = armv7 arm64
TARGET := iphone:clang:10.3:10.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = KKPHIMLite
KKPHIMLite_FILES = main.m AppDelegate.m PlayerViewController.m
KKPHIMLite_FRAMEWORKS = UIKit Foundation WebKit AVFoundation CoreMedia
KKPHIMLite_CFLAGS = -fobjc-arc -fno-modules -Wno-deprecated-module-dot-map
KKPHIMLite_LDFLAGS = -Wl,-ld_classic

ADDITIONAL_OBJCFLAGS = -fno-modules -Wno-deprecated-module-dot-map

include $(THEOS_MAKE_PATH)/application.mk
