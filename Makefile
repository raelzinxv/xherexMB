# Theos dylib build for Mamoball
# Compila: make package (gera .deb) ou make (gera .dylib em .theos/obj/)

export ARCHS = arm64
export TARGET = iphone:clang:16.5:15.0
export THEOS = /home/rael/theos
export SDKVERSION = 16.5

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = MamoballDylib
MamoballDylib_FILES = src/main.mm src/FloatingButton.mm
MamoballDylib_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -I./src
MamoballDylib_LDFLAGS = -framework UIKit -framework Foundation -framework QuartzCore
MamoballDylib_INSTALL_PATH = /usr/lib
MamoballDylib_CODESIGN_FLAGS = -Sentitlements.xml

include $(THEOS)/makefiles/library.mk

# Custom target para copiar para dylibs/staging/
stage::
	@mkdir -p dylibs/staging
	@cp -f .theos/obj/debug/arm64/MamoballDylib.dylib dylibs/staging/MamoballDylib_$(shell date +%Y%m%d_%H%M%S)_$(shell git rev-parse --short HEAD 2>/dev/null || echo nogit).dylib
	@echo "Copiado para dylibs/staging/"
