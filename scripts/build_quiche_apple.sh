#!/usr/bin/env bash
set -euo pipefail

# Build static libquiche.a for macOS and iOS architectures via cargo
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
QUICHE_DIR="$(cd "$SCRIPT_DIR/../third_party/quiche" && pwd)"
OUT_ROOT="$SCRIPT_DIR/../build/quiche"

# Resolve rustup toolchain — needed for cross-compilation targets.
# Homebrew rustc doesn't ship cross-compilation std libs, so we must use
# rustup-managed cargo AND rustc together.
RUSTUP_TOOLCHAIN_DIR="${RUSTUP_HOME:-$HOME/.rustup}/toolchains/stable-aarch64-apple-darwin"
if [ -x "$RUSTUP_TOOLCHAIN_DIR/bin/cargo" ]; then
  export CARGO="$RUSTUP_TOOLCHAIN_DIR/bin/cargo"
  export RUSTC="$RUSTUP_TOOLCHAIN_DIR/bin/rustc"
else
  export CARGO="${CARGO:-cargo}"
fi

# No CARGO_PROFILE_RELEASE_* overrides here on purpose. quiche's workspace Cargo.toml sets
# `[profile.release] debug = true`, and the obvious fix — CARGO_PROFILE_RELEASE_DEBUG=false —
# makes cargo pass rustc `-C strip=debuginfo`, whose Mach-O strip leaves a LINKEDIT that the
# linker then refuses:
#   ld: mis-aligned LINKEDIT string pool ... in libquiche.dylib
# breaking the JNI wrapper link. The size it buys is irrelevant anyway: Mach-O keeps DWARF in a
# separate .dSYM, so the .dylib is ~2.7 MB either way. Only the static archive carries the
# weight, and that is handled by the explicit `strip -S` below.

# Cargo target → output path mapping
# Format: "rust_target output_sdk output_arch"
TARGETS=(
  "aarch64-apple-darwin macosx arm64"
  "x86_64-apple-darwin macosx x86_64"
  "aarch64-apple-ios iphoneos arm64"
  "aarch64-apple-ios-sim iphone arm64"
)

for entry in "${TARGETS[@]}"; do
  read -r RUST_TARGET SDK ARCH <<<"$entry"

  PREFIX="$OUT_ROOT/$SDK/$ARCH"
  mkdir -p "$PREFIX/lib" "$PREFIX/include"

  echo "▶️  Building quiche for $RUST_TARGET ($SDK/$ARCH)..."

  # quiche 0.28 built a vendored BoringSSL from its own build.rs and always picked the
  # "iphoneos" sysroot for aarch64, so the sim target needed build.rs patched. Since 0.29 the
  # vendored copy is gone and the TLS backend is the `boring` crate, whose build script picks
  # the Apple sysroot from the target triple itself. No patching needed.

  # For iOS targets, use `cargo rustc --crate-type staticlib` to avoid cdylib
  # linking which fails due to missing iOS SDK symbols (___chkstk_darwin).
  # We only need the static library anyway.
  if [[ "$RUST_TARGET" == *"-ios"* ]]; then
    "$CARGO" rustc \
      --manifest-path "$QUICHE_DIR/quiche/Cargo.toml" \
      --target "$RUST_TARGET" \
      --features ffi \
      --release \
      --crate-type staticlib
  else
    "$CARGO" build \
      --manifest-path "$QUICHE_DIR/quiche/Cargo.toml" \
      --target "$RUST_TARGET" \
      --features ffi \
      --release
  fi

  # Restore build.rs if we patched it
  if [[ -f "$QUICHE_DIR/quiche/src/build.rs.bak" ]]; then
    mv "$QUICHE_DIR/quiche/src/build.rs.bak" "$QUICHE_DIR/quiche/src/build.rs"
  fi

  # The .a needs stripping by hand. Cargo's `strip` profile option is a *link-time* rustc flag,
  # and a staticlib is never linked — cargo just archives the object files — so it has literally
  # no effect there (88.5 MB with and without). The bulk is DWARF in BoringSSL's C++ objects and
  # in prebuilt Rust std, neither of which cargo's profile reaches. `strip -S` drops debug
  # symbols from every archive member, keeping the symbol table that linking needs: 88.5 -> 11.5
  # MB, which is what the published iOS cinterop klib embeds. The .dylib is left alone: Mach-O
  # keeps its DWARF in a separate .dSYM, so it is ~2.7 MB regardless.
  CARGO_OUT="$QUICHE_DIR/target/$RUST_TARGET/release"
  strip -S "$CARGO_OUT/libquiche.a"

  # Copy the static library
  cp "$CARGO_OUT/libquiche.a" "$PREFIX/lib/"

  # Copy headers
  cp "$QUICHE_DIR/quiche/include/quiche.h" "$PREFIX/include/"

  echo "✅  libquiche.a → $PREFIX/lib/libquiche.a"
done
