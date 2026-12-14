ARCHS = armv7 arm64
TARGET := iphone:clang:10.3:10.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = KKPHIMLite
KKPHIMLite_FILES = main.m AppDelegate.m PlayerViewController.m
KKPHIMLite_FRAMEWORKS = UIKit Foundation AVFoundation CoreMedia
KKPHIMLite_CFLAGS = -fobjc-arc -fno-modules
KKPHIMLite_LDFLAGS = -Wl,-ld_classic


include $(THEOS_MAKE_PATH)/application.mk
