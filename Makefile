# ==============================================================================
# Cannonball (OutRun Engine) — 32-bit iOS 6 Theos Makefile
# Upstream Source: https://github.com/djyt/cannonball
# Target Devices : iPhone 3GS / 4 / 4S / 5 / iPad 2-4 / iPod Touch 4G-5G
# ==============================================================================

export ARCHS = armv7 armv7s
export TARGET = iphone:clang:6.1:6.0
export THEOS_PACKAGE_DIR_NAME = packages

# Boost header-only dependency (property_tree, crc, smart_ptr)
BOOST_INC ?= $(THEOS)/vendor/include

# Strip debug symbols on release packaging
export STRIP = 1
DEBUG ?= 0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = Cannonball
Cannonball_INSTALL_PATH = /Applications

# ------------------------------------------------------------------------------
# Source Enumeration (Uses real djyt/cannonball tree, excludes SDL2 main.cpp)
# ------------------------------------------------------------------------------
CANNONBALL_ENGINE_SRCS       := $(wildcard src/main/engine/*.cpp)
CANNONBALL_ENGINE_AUDIO_SRCS := $(wildcard src/main/engine/audio/*.cpp)
CANNONBALL_FRONTEND_SRCS     := $(wildcard src/main/frontend/*.cpp)
CANNONBALL_HWAUDIO_SRCS      := $(wildcard src/main/hwaudio/*.cpp)
CANNONBALL_HWVIDEO_SRCS      := $(wildcard src/main/hwvideo/*.cpp)
CANNONBALL_DIRECTX_SRCS      := $(wildcard src/main/directx/*.cpp)
CANNONBALL_CORE_SRCS         := $(filter-out src/main/main.cpp, $(wildcard src/main/*.cpp))

# Native iOS 6 CocoaTouch / OpenGL ES / CoreAudio abstraction layer
CANNONBALL_IOS6_SRCS := \
	src/main/ios6/ios6_main.mm \
	src/main/ios6/render_gles.mm \
	src/main/ios6/audio_coreaudio.mm \
	src/main/ios6/input_touch.mm

Cannonball_FILES = \
	$(CANNONBALL_IOS6_SRCS) \
	$(CANNONBALL_CORE_SRCS) \
	$(CANNONBALL_ENGINE_SRCS) \
	$(CANNONBALL_ENGINE_AUDIO_SRCS) \
	$(CANNONBALL_FRONTEND_SRCS) \
	$(CANNONBALL_HWAUDIO_SRCS) \
	$(CANNONBALL_HWVIDEO_SRCS) \
	$(CANNONBALL_DIRECTX_SRCS)

# ------------------------------------------------------------------------------
# Compiler & Linker Flags (32-bit ARMv7 / ARMv7s · iOS 6.0 ABI)
# ------------------------------------------------------------------------------
Cannonball_CFLAGS = \
	-O2 \
	-marm \
	-miphoneos-version-min=6.0 \
	-mfpu=neon -mfloat-abi=softfp

# The iOS SDK's libstdc++ is GCC 4.2-era and lacks these C++11 headers, but Boost.Config
# (1.58) does not detect that. Tell Boost explicitly so it uses its own implementations.
BOOST_COMPAT_DEFS := \
	-DBOOST_NO_CXX11_HDR_TUPLE= \
	-DBOOST_NO_CXX11_ALLOCATOR= \
	-DBOOST_NO_CXX11_HDR_TYPE_TRAITS= \
	-DBOOST_NO_CXX11_SMART_PTR= \
	-DBOOST_NO_CXX11_HDR_FUNCTIONAL= \
	-DBOOST_NO_CXX11_HDR_ARRAY= \
	-DBOOST_NO_CXX11_HDR_CHRONO= \
	-DBOOST_NO_CXX11_HDR_THREAD= \
	-DBOOST_NO_CXX11_HDR_MUTEX= \
	-DBOOST_NO_CXX11_HDR_ATOMIC= \
	-DBOOST_NO_CXX11_HDR_CONDITION_VARIABLE= \
	-DBOOST_NO_CXX11_HDR_FUTURE= \
	-DBOOST_NO_CXX11_HDR_RATIO= \
	-DBOOST_NO_CXX11_HDR_RANDOM= \
	-DBOOST_NO_CXX11_HDR_REGEX= \
	-DBOOST_NO_CXX11_HDR_SYSTEM_ERROR= \
	-DBOOST_NO_CXX11_HDR_TYPEINDEX= \
	-DBOOST_NO_CXX11_HDR_CODECVT= \
	-DBOOST_NO_CXX11_HDR_FORWARD_LIST= \
	-DBOOST_NO_CXX11_RVALUE_REFERENCES= \
	-DBOOST_NO_RVALUE_REFERENCES= \
	-DBOOST_NO_CXX11_VARIADIC_TEMPLATES= \
	-DBOOST_NO_VARIADIC_TEMPLATES=

Cannonball_CCFLAGS = \
	-std=c++11 \
	-stdlib=libstdc++ \
	-O2 \
	-marm \
	-miphoneos-version-min=6.0 \
	-mfpu=neon -mfloat-abi=softfp \
	-DCANNONBALL_IOS6=1 \
	-DWITH_OPENGLES=1 \
	-DCOMPILE_SOUND_CODE=1 \
	-DCANNONBALL_GLES2=1 \
	-DCANNONBALL_AUDIO_QUEUE=1 \
	-DCANNONBALL_ROM_DIR=\"/var/mobile/Documents/Cannonball\" \
	-Isrc/main/compat \
	$(BOOST_COMPAT_DEFS) \
	-Isrc/main \
	-Isrc/main/ios6 \
	-Isrc/main/sdl2 \
	-isystem $(BOOST_INC) \
	-Wall \
	-Wno-unused-private-field \
	-Wno-deprecated-declarations \
	-Wno-dangling-else \
	-Wno-parentheses \
	-Wno-unused-local-typedef \
	-Wno-error

# ARC for Objective-C / Objective-C++ (set under every name Theos may use)
Cannonball_OBJCFLAGS = -fobjc-arc
Cannonball_OBJCXXFLAGS = -fobjc-arc

Cannonball_OBJCCFLAGS = \
	$(Cannonball_CCFLAGS) \
	-fobjc-arc

Cannonball_LDFLAGS = \
	-stdlib=libstdc++ \
	-miphoneos-version-min=6.0 \
	-Wl,-dead_strip

# ------------------------------------------------------------------------------
# Apple iOS 6 Frameworks & System Libraries
# ------------------------------------------------------------------------------
Cannonball_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore OpenGLES AudioToolbox CoreAudio AVFoundation CoreMotion
Cannonball_LIBRARIES = z stdc++

# Entitlements signing via ldid for jailbroken / ad-hoc iOS 6 deployment
Cannonball_CODESIGN_FLAGS = -Sentitlements.plist

# Bundle resources (Info.plist, Icon@2x)
Cannonball_RESOURCE_DIRS = Resources

include $(THEOS_MAKE_PATH)/application.mk

# ------------------------------------------------------------------------------
# Staging & Post-Package Verification Hooks
# ------------------------------------------------------------------------------
after-Cannonball-stage::
	@echo "==> Staging Cannonball config.xml and widescreen tilemaps..."
	@mkdir -p "$(THEOS_STAGING_DIR)/Applications/Cannonball.app/res"
	@cp -f res/* "$(THEOS_STAGING_DIR)/Applications/Cannonball.app/res/" 2>/dev/null || true
ifneq ($(ROMS_DIR),)
	@echo "==> Bundling ROM files from $(ROMS_DIR) into the app (private build, do not distribute)..."
	@mkdir -p "$(THEOS_STAGING_DIR)/Applications/Cannonball.app/roms"
	@cp -f "$(ROMS_DIR)"/* "$(THEOS_STAGING_DIR)/Applications/Cannonball.app/roms/"
endif
	@echo "==> Verifying 32-bit Mach-O architecture slices:"
	@lipo -info "$(THEOS_STAGING_DIR)/Applications/Cannonball.app/Cannonball" 2>/dev/null || file "$(THEOS_STAGING_DIR)/Applications/Cannonball.app/Cannonball" || true
