#!/usr/bin/env bash
# Android: quickai-whisper for phones (arm64-v8a) and the emulator (x86_64), Android 9 (API 28) and later, with the
# Android NDK, into build/out/android/<abi>/quickai-whisper and dist/quickai-whisper-<version>-android.tar.gz.
# QuickAI for Android packs it as a native library of the app (lib<name>.so in jniLibs/<abi>/), which Android unpacks
# into a folder it may run programs from, and starts it as the desktop does.
#
# One program with nothing beside it: whisper.cpp linked in, the C++ runtime linked in (c++_static), only Android's own
# libc, libm and libdl needed. arm64-v8a is built for ARMv8.2-A with the dot product (phones from about 2018 on), as the
# app's llama-server; x86_64 is the portable build (SSE 4.2, which every x86_64 Android device has).
#
# ANDROID_NDK_HOME (or the newest NDK under $ANDROID_HOME/ndk, ~/Android/Sdk by default) gives the compilers; cmake and
# ninja are the SDK's (sdkmanager "cmake;3.22.1") or this computer's. ABIS="arm64-v8a x86_64" and ANDROID_API=28 by
# default. The programs are aligned for 16 KB memory pages, which newer phones use.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
SDK="${ANDROID_HOME:-$HOME/Android/Sdk}"
NDK="${ANDROID_NDK_HOME:-$(ls -d "$SDK"/ndk/* 2>/dev/null | sort -V | tail -1)}"
if [ ! -f "$NDK/build/cmake/android.toolchain.cmake" ]; then
    echo "error: no Android NDK (set ANDROID_NDK_HOME)" >&2
    exit 1
fi
CMAKE_DIR="$(ls -d "$SDK"/cmake/* 2>/dev/null | sort -V | tail -1)"
if [ -x "$CMAKE_DIR/bin/cmake" ]; then
    CMAKE="$CMAKE_DIR/bin/cmake" NINJA="$CMAKE_DIR/bin/ninja"
else
    CMAKE="$(command -v cmake)" NINJA="$(command -v ninja)"
fi
STRIP="$NDK/toolchains/llvm/prebuilt/$(uname -s | tr 'A-Z' 'a-z')-x86_64/bin/llvm-strip"
ABIS="${ABIS:-arm64-v8a x86_64}"
API="${ANDROID_API:-28}"
OUT="$ROOT_DIR/build/out/android"
rm -rf "$OUT" && mkdir -p "$OUT"
for abi in $ABIS; do
    case "$abi" in
        arm64-v8a) arch=(-DGGML_CPU_ARM_ARCH=armv8.2-a+dotprod) ;;
        x86_64) arch=(-DQUICKAI_WHISPER_CPU=portable) ;;
        *) echo "error: build/android.sh builds arm64-v8a and x86_64, not $abi" >&2; exit 1 ;;
    esac
    echo "==> Android, $abi"
    "$CMAKE" -S "$ROOT_DIR" -B "$ROOT_DIR/build/out/android-$abi" -G Ninja -DCMAKE_MAKE_PROGRAM="$NINJA" \
        -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" -DANDROID_ABI="$abi" \
        -DANDROID_PLATFORM="android-$API" -DANDROID_STL=c++_static -DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON \
        -DCMAKE_BUILD_TYPE=Release "${arch[@]}" >/dev/null
    "$CMAKE" --build "$ROOT_DIR/build/out/android-$abi" -j "$(nproc)" --target quickai-whisper
    mkdir -p "$OUT/$abi"
    "$STRIP" -o "$OUT/$abi/quickai-whisper" "$ROOT_DIR/build/out/android-$abi/quickai-whisper"
done
stage_notices "$OUT"
PKG="quickai-whisper-$VERSION-android"
rm -rf "$ROOT_DIR/build/out/$PKG" && cp -r "$OUT" "$ROOT_DIR/build/out/$PKG"
tar -C "$ROOT_DIR/build/out" -czf "$DIST_DIR/$PKG.tar.gz" "$PKG"
echo "==> $DIST_DIR/$PKG.tar.gz"
