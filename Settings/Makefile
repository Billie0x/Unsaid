include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = UnsaidSettings
UnsaidSettings_FILES = USDRootListController.m USDHeaderView.m USDCells.m USDSettings.m
# Settings loads the tweak too, so the shared ruler class needs its own name here.
UnsaidSettings_CFLAGS = -fobjc-arc -DUSDRulerView=USDSettingsRulerView
UnsaidSettings_FRAMEWORKS = UIKit QuartzCore AudioToolbox
UnsaidSettings_PRIVATE_FRAMEWORKS = Preferences
UnsaidSettings_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS_MAKE_PATH)/bundle.mk
