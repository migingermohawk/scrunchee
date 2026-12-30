#!/usr/bin/env bash
# Local Linux build wrapper — mirrors build.yml's build-linux-x64 CI job,
# but with a persistent, skip-if-already-built cache for the expensive
# native media stack that linux/packaging/build-libmpv.sh compiles from
# source (ffmpeg, shaderc, libplacebo, mpv). CI gets this for free via
# actions/cache; build-libmpv.sh itself has no internal "skip if already
# built" logic, so a naive repeat local build re-does that multi-hour
# compile every single time. This wrapper adds that check.
#
# Usage:
#   ./scripts/build-linux-local.sh [--cache-dir DIR] [--skip-apt]
#
# First run: installs system dependencies (needs sudo), builds libmpv from
# source (the expensive part — can take hours on weak hardware), then
# builds the Flutter app.
#
# Subsequent runs: if the cache dir already has a built libmpv, that whole
# step is skipped entirely — only `flutter build linux` (minutes, not
# hours) runs. Delete the cache dir (or pass a different --cache-dir) to
# force a full libmpv rebuild, e.g. after bumping the mpv/ffmpeg version in
# build-libmpv.sh.
#
# --cache-dir defaults to <repo>/.build-cache — inside the repo checkout so
# it lands on whatever persistent storage the checkout itself lives on,
# not a container's ephemeral layer. Override if you want it elsewhere.
#
# --skip-apt (or SKIP_APT=1) skips the system-dependency install step, for
# re-runs on a machine that already has them.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE_DIR="${REPO_ROOT}/.build-cache"
SKIP_APT="${SKIP_APT:-0}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --cache-dir)
      CACHE_DIR="$2"
      shift 2
      ;;
    --skip-apt)
      SKIP_APT=1
      shift
      ;;
    *)
      echo "Unknown argument: $1" >&2
      echo "Usage: $0 [--cache-dir DIR] [--skip-apt]" >&2
      exit 1
      ;;
  esac
done

LIBMPV_PREFIX="${CACHE_DIR}/libmpv-prefix"

echo "=== Scrunchee local Linux build ==="
echo "Repo root:     ${REPO_ROOT}"
echo "Cache dir:     ${CACHE_DIR}"
echo "libmpv prefix: ${LIBMPV_PREFIX}"
echo ""

mkdir -p "${CACHE_DIR}"

# --- Step 1: system dependencies (needs root) ---
if [[ "${SKIP_APT}" == "1" ]]; then
  echo "==> Skipping apt install (--skip-apt / SKIP_APT=1)"
else
  echo "==> Installing system dependencies (sudo apt-get, one-time unless packages change)..."
  # default-jdk: the `jni` package (transitive dep, Android FFI) is also
  # declared as a linux ffiPlugin, so its CMakeLists.txt runs
  # find_package(JNI REQUIRED) even on this desktop build. GitHub Actions'
  # ubuntu-latest runners ship a JDK by default, masking this dependency
  # there.
  sudo apt-get update
  sudo apt-get install -y \
    clang cmake meson ninja-build pkg-config nasm libgtk-3-dev libevdev-dev liblzma-dev \
    libstdc++-12-dev libasound2-dev libass-dev libfreetype-dev libfontconfig-dev libfribidi-dev \
    libharfbuzz-dev libepoxy-dev libegl-dev libgl-dev libgnutls28-dev libpipewire-0.3-dev \
    libva-dev libvdpau-dev libx11-dev libxext-dev libxrandr-dev libxcursor-dev libxi-dev \
    libxss-dev libxpresent-dev libxkbcommon-dev libpulse-dev libdbus-1-dev libdrm-dev \
    libgbm-dev libwayland-dev wayland-protocols liblcms2-dev libmujs-dev liblua5.2-dev \
    ruby ruby-dev rubygems build-essential rpm libarchive-tools imagemagick libcurl4-openssl-dev \
    default-jdk
fi

# --- Step 2: libmpv — the expensive step, skipped if the cache already has it ---
# build-libmpv.sh hardcodes its output to "$(pwd)/libmpv-prefix" (not an
# env var it reads), so redirecting the output location means cd-ing into
# the cache dir before invoking it, rather than passing a variable through.
# meson installs libmpv.so under a multiarch triplet subdir (e.g.
# lib/x86_64-linux-gnu/), not directly under lib/ — check both so this
# actually detects an existing build instead of silently re-compiling it.
if compgen -G "${LIBMPV_PREFIX}/lib/libmpv.so*" > /dev/null 2>&1 || \
   compgen -G "${LIBMPV_PREFIX}/lib/*/libmpv.so*" > /dev/null 2>&1; then
  echo "==> libmpv already built at ${LIBMPV_PREFIX} — skipping the native compile."
  echo "    (delete ${LIBMPV_PREFIX} to force a rebuild, e.g. after an mpv/ffmpeg version bump)"
else
  echo "==> Building libmpv from source (ffmpeg + shaderc + libplacebo + mpv) — this is the slow part."
  START=$(date +%s)
  (cd "${CACHE_DIR}" && bash "${REPO_ROOT}/linux/packaging/build-libmpv.sh")
  END=$(date +%s)
  echo "==> libmpv build finished in $(( (END - START) / 60 )) minute(s)."
fi

# --- Step 3: Flutter build, linked against the (cached or freshly-built) libmpv ---
export PKG_CONFIG_PATH="${LIBMPV_PREFIX}/lib/pkgconfig:${LIBMPV_PREFIX}/lib/$(uname -m)-linux-gnu/pkgconfig:${PKG_CONFIG_PATH:-}"

cd "${REPO_ROOT}"
flutter config --enable-linux-desktop
flutter pub get --enforce-lockfile --no-example

echo "==> Building Flutter Linux release..."
RAW_BUILD_NUMBER="${APP_BUILD_NUMBER:-$(grep '^version:' pubspec.yaml | sed 's/.*+//' | tr -d '[:space:]')}"
RAW_GIT_COMMIT="${GIT_COMMIT:-$(git rev-parse --short HEAD 2>/dev/null || echo unknown)}"
BUILD_START=$(date +%s)
flutter build linux --release \
  --dart-define=ENABLE_UPDATE_CHECK=true \
  --dart-define=APP_BUILD_NUMBER="${RAW_BUILD_NUMBER}" \
  --dart-define=GIT_COMMIT="${RAW_GIT_COMMIT}"
BUILD_END=$(date +%s)
echo "==> flutter build linux finished in $(( (BUILD_END - BUILD_START) / 60 )) minute(s)."

echo ""
echo "=== Build complete ==="
echo "Bundle: ${REPO_ROOT}/build/linux/x64/release/bundle"
