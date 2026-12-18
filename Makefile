ARCHS = armv7 arm64
TARGET = iphone:clang:10.3:10.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = KKPHIMLite
KKPHIMLite_FILES = main.m AppDelegate.m PlayerViewController.m LocalHLSProxy.m
KKPHIMLite_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore WebKit  AVKit AVFoundation CoreMedia

KKPHIMLite_CFLAGS = -fobjc-arc -fno-modules -fno-exceptions -fno-objc-exceptions -Wno-deprecated-module-dot-map
KKPHIMLite_LDFLAGS = -Wl,-ld_classic -Wl,-U,_objc_msgSend_stret -Wl,-U,__Unwind_SjLj_Register -Wl,-U,__Unwind_SjLj_Resume -Wl,-U,__Unwind_SjLj_Unregister

ADDITIONAL_OBJCFLAGS = -fno-modules -fno-exceptions -fno-objc-exceptions -Wno-deprecated-module-dot-map

include $(THEOS_MAKE_PATH)/application.mk
