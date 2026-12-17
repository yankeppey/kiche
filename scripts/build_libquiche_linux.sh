#!/usr/bin/env bash
set -euo pipefail

# Build libquiche.{a,so} for Linux via cargo. Native build on a Linux host —
# BoringSSL cross-compiles poorly, so no Docker/mingw here.
#
# Usage: scripts/build_libquiche_linux.sh [x86_64|arm64]
# Output layout (flat — matches what build_quiche_jni_linux.sh / Gradle's
# LIBQUICHE_JVM_NATIVE_ROOT expect):
#   build/quiche/linux/<arch>/libquiche.a
#   build/quiche/linux/<arch>/libquiche.so
#   build/quiche/linux/<arch>/include/quiche.h

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
QUICHE_DIR="$PROJECT_ROOT/third_party/quiche"
OUT_ROOT="$PROJECT_ROOT/build/quiche/linux"

ARCH="${1:-x86_64}"
case "$ARCH" in
  x86_64)        RUST_TARGET="x86_64-unknown-linux-gnu" ;;
  arm64|aarch64) RUST_TARGET="aarch64-unknown-linux-gnu"; ARCH="arm64" ;;
  *) echo "Unsupported arch: $ARCH (expected x86_64 or arm64)" >&2; exit 1 ;;
esac

CARGO="${CARGO:-cargo}"

# No CARGO_PROFILE_RELEASE_* override: on Apple it made rustc emit an unlinkable Mach-O (see
# build_quiche_apple.sh), and the explicit strip below already removes everything, so there is
# nothing left for it to do here.

echo "▶️  Building libquiche for $RUST_TARGET ..."
"$CARGO" build \
  --manifest-path "$QUICHE_DIR/quiche/Cargo.toml" \
  --target "$RUST_TARGET" \
  --features ffi \
  --release

PREFIX="$OUT_ROOT/$ARCH"
mkdir -p "$PREFIX/include"
cp "$QUICHE_DIR/target/$RUST_TARGET/release/libquiche.a"  "$PREFIX/"
cp "$QUICHE_DIR/target/$RUST_TARGET/release/libquiche.so" "$PREFIX/"
cp "$QUICHE_DIR/quiche/include/quiche.h"                  "$PREFIX/include/"

# ELF embeds DWARF in the artifact itself, and the env override above only covers the Rust
# crates — BoringSSL's C++ objects and prebuilt Rust std still carry it. This is what shipped a
# 26 MB libquiche.so in 0.28.0-1 (89% .debug_*) and a 42 MB one in 0.30.1-1 (92%).
# --strip-debug keeps .dynsym, so the exported quiche_* stay resolvable for the JNI wrapper
# (verified on the published 0.28.0-1 artifact: 25.8 -> 2.8 MB, all 168 exports intact).
strip --strip-debug "$PREFIX/libquiche.so"

echo "✅  libquiche.{a,so} → $PREFIX/"
