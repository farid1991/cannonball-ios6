#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Cannonball iOS 6 (32-bit armv7 armv7s) Automated Theos Build Script
# ==============================================================================

if [ -z "${THEOS:-}" ]; then
  echo "Error: \$THEOS environment variable is not set."
  echo "Example: export THEOS=~/theos"
  exit 1
fi

ROMS_DIR=""
usage() {
  echo "Usage: ./build_ios6.sh [--with-roms [DIR]]"
  echo ""
  echo "  --with-roms [DIR]   Bundle the unzipped OutRun Rev B ROM files from DIR (default: ./roms)"
  echo "                      into the app. For private builds only: do not distribute that package."
}
while [ $# -gt 0 ]; do
  case "$1" in
    --with-roms)
      if [ -n "${2:-}" ] && [ "${2#-}" = "$2" ]; then ROMS_DIR="$2"; shift; else ROMS_DIR="roms"; fi
      ;;
    --with-roms=*) ROMS_DIR="${1#*=}" ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1"; usage; exit 1 ;;
  esac
  shift
done

if [ -n "$ROMS_DIR" ]; then
  if [ ! -d "$ROMS_DIR" ]; then
    echo "Error: ROM directory not found: $ROMS_DIR"
    exit 1
  fi
  ROMS_DIR="$(cd "$ROMS_DIR" && pwd)"
  ROM_COUNT="$(find "$ROMS_DIR" -maxdepth 1 -type f | wc -l | tr -d ' ')"
  if [ "$ROM_COUNT" -eq 0 ]; then
    echo "Error: no files found in $ROMS_DIR"
    exit 1
  fi
  echo "==> Bundling $ROM_COUNT ROM files from $ROMS_DIR (private build: do not distribute the .deb)"
fi

CANNONBALL_DIR="cannonball-upstream"

if [ ! -d "$CANNONBALL_DIR" ]; then
  echo "==> Cloning djyt/cannonball..."
  git clone --depth 1 https://github.com/djyt/cannonball.git "$CANNONBALL_DIR"
fi

echo "==> Syncing upstream engine/frontend/hw sources..."
mkdir -p src/main res
cp -R "$CANNONBALL_DIR/src/main/engine"   src/main/
cp -R "$CANNONBALL_DIR/src/main/frontend" src/main/
cp -R "$CANNONBALL_DIR/src/main/hwaudio"  src/main/
cp -R "$CANNONBALL_DIR/src/main/hwvideo"  src/main/
cp -R "$CANNONBALL_DIR/src/main/directx"  src/main/
cp -f "$CANNONBALL_DIR/src/main/"*.cpp   src/main/ 2>/dev/null || true
cp -f "$CANNONBALL_DIR/src/main/"*.hpp   src/main/ 2>/dev/null || true
cp -f "$CANNONBALL_DIR/res/"*.bin        res/      2>/dev/null || true

# Remove desktop SDL2 main.cpp so src/main/ios6/ios6_main.mm provides UIApplicationMain
# (Keep our native iOS 6 shim headers in src/main/sdl2/)
rm -f src/main/main.cpp

# Apply pre-build iOS 6 upstream patch idempotently
if [ -f "patches/cannonball-ios6.patch" ]; then
  if git apply --reverse --check patches/cannonball-ios6.patch >/dev/null 2>&1; then
    echo "==> Pre-build patch already applied (skipping)."
  elif git apply --check patches/cannonball-ios6.patch >/dev/null 2>&1; then
    echo "==> Applying patches/cannonball-ios6.patch..."
    git apply patches/cannonball-ios6.patch
  elif command -v patch >/dev/null 2>&1; then
    echo "==> Applying patches/cannonball-ios6.patch via patch..."
    patch -p1 -N < patches/cannonball-ios6.patch
  else
    echo "Error: Unable to apply patches/cannonball-ios6.patch cleanly."
    exit 1
  fi
fi

# Source fixups for the iOS 6 SDK's C++03-era libstdc++ (idempotent; upstream files are re-copied each run).
# Its fstream constructors only accept const char*, not std::string.
if [ -f src/main/romloader.cpp ]; then
  sed -i -E 's/(std::ifstream[[:space:]]+[A-Za-z_][A-Za-z_0-9]*\()file,/\1file.c_str(),/' src/main/romloader.cpp
fi

# Resolve Boost headers safely in Bash
BOOST_DETECTED="${BOOST_INC:-${THEOS}/vendor/include}"
if [ ! -d "$BOOST_DETECTED/boost" ]; then
  for candidate in "${THEOS}/vendor/include" "/usr/include" "/usr/local/include" "/opt/homebrew/include"; do
    if [ -d "$candidate/boost" ]; then
      BOOST_DETECTED="$candidate"
      break
    fi
  done
fi

if [ ! -d "$BOOST_DETECTED/boost" ]; then
  BOOST_VER="1_58_0"
  BOOST_LOCAL=".boost/boost_${BOOST_VER}"
  if [ ! -d "$BOOST_LOCAL/boost" ]; then
    echo "==> Boost not found, downloading Boost ${BOOST_VER//_/.} headers..."
    mkdir -p .boost
    BOOST_TAR=".boost/boost_${BOOST_VER}.tar.bz2"
    curl -fL -o "$BOOST_TAR" "https://archives.boost.io/release/${BOOST_VER//_/.}/source/boost_${BOOST_VER}.tar.bz2" \
      || curl -fL -o "$BOOST_TAR" "https://boostorg.jfrog.io/artifactory/main/release/${BOOST_VER//_/.}/source/boost_${BOOST_VER}.tar.bz2" \
      || { echo "Error: could not download Boost. Pass BOOST_INC=/path/to/boost_1_xx_0"; exit 1; }
    tar -xjf "$BOOST_TAR" -C .boost "boost_${BOOST_VER}/boost"
    rm -f "$BOOST_TAR"
  fi
  BOOST_DETECTED="$PWD/$BOOST_LOCAL"
fi
echo "==> Using Boost headers at: $BOOST_DETECTED"

BUILD_TARGET="$(sed -n 's/^export TARGET[[:space:]]*=[[:space:]]*//p' Makefile)"
BUILD_ARCHS="$(sed -n 's/^export ARCHS[[:space:]]*=[[:space:]]*//p' Makefile)"
echo "==> Building Cannonball for ${BUILD_ARCHS} (${BUILD_TARGET})..."
make clean
make package FINALPACKAGE=1 BOOST_INC="$BOOST_DETECTED" ROMS_DIR="$ROMS_DIR" ${ROMS_DIR:+PACKAGE_BUILDNAME=roms} -j"$(nproc 2>/dev/null || sysctl -n hw.ncpu)"

echo "==> Done! Packages written to ./packages/"
ls -lh packages/
