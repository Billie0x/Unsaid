# make package FINALPACKAGE=1                                  -> rootless
# make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide    -> RootHide (roothide/theos)
export TARGET := iphone:clang:latest:15.0
export ARCHS ?= arm64 arm64e
THEOS_PACKAGE_SCHEME ?= rootless
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Unsaid
Unsaid_FILES = Tweak.x Scrubber.m RulerView.m TextEngine.m Crumble.m Sounds.m Drawer.m Pet.m Boss.m
Unsaid_CFLAGS = -fobjc-arc
Unsaid_FRAMEWORKS = UIKit QuartzCore AudioToolbox
# Plain Objective-C swizzling: nothing here patches code pages.
Unsaid_LOGOS_DEFAULT_GENERATOR = internal

include $(THEOS_MAKE_PATH)/tweak.mk
SUBPROJECTS += Settings
include $(THEOS_MAKE_PATH)/aggregate.mk
