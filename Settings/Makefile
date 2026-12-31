include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = UnsaidSettings
UnsaidSettings_FILES = USDRootListController.m USDHeaderView.m USDCells.m USDSettings.m
# Settings loads the tweak too, so the shared classes need their own names here.
UnsaidSettings_CFLAGS = -fobjc-arc -DUSDRulerView=USDSettingsRulerView -DUSDPetView=USDSettingsPetView
UnsaidSettings_FRAMEWORKS = UIKit QuartzCore AudioToolbox
UnsaidSettings_PRIVATE_FRAMEWORKS = Preferences
UnsaidSettings_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS_MAKE_PATH)/bundle.mk
