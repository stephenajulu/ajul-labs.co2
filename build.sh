#!/usr/bin/env bash
set -euo pipefail

REQUIRED_VER="0.160.0"
DOWNLOAD_VER="${CUSTOM_HUGO_VERSION:-0.160.1}"
CACHE_DIR="${XDG_CACHE_HOME:-/tmp}/hugo_bin_${DOWNLOAD_VER}"
LOCAL_BIN="./.hugo_bin/hugo"

version_ge() {
  [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n1)" = "$2" ]
}

extract_semver() {
  sed -nE 's/.*v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' | head -n1
}

detect_arch() {
  case "$(uname -m)" in
    x86_64|amd64) echo "amd64" ;;
    aarch64|arm64) echo "arm64" ;;
    *)
      echo "Unsupported architecture for Hugo binary download: $(uname -m)" >&2
      exit 1
      ;;
  esac
}

BASE_URL_ARGS=()
if [ -n "${RENDER_EXTERNAL_URL:-}" ]; then
  BASE_URL_ARGS=(--baseURL "${RENDER_EXTERNAL_URL}")
elif [ -n "${URL:-}" ]; then
  BASE_URL_ARGS=(--baseURL "${URL}")
fi

# 1. Use system Hugo only when it is Extended and >= 0.160.0
if command -v hugo >/dev/null 2>&1; then
  NATIVE_OUT="$(hugo version || true)"
  NATIVE_VER="$(printf '%s\n' "${NATIVE_OUT}" | extract_semver)"
  if [ -n "${NATIVE_VER}" ] && version_ge "${NATIVE_VER}" "${REQUIRED_VER}" && printf '%s' "${NATIVE_OUT}" | grep -q "extended"; then
    echo "==> Using native Hugo (${NATIVE_OUT})"
    hugo --gc --minify ${BASE_URL_ARGS[@]+"${BASE_URL_ARGS[@]}"}
    echo "==> Build complete: ./public/"
    exit 0
  fi
  echo "==> Native Hugo (${NATIVE_VER:-unknown}) is older than ${REQUIRED_VER} or not extended; using Hugo Extended v${DOWNLOAD_VER}."
else
  echo "==> Native Hugo not found; using Hugo Extended v${DOWNLOAD_VER}."
fi

# 2. Custom Render Linux binary install (when Render ships Hugo < 0.160.0 or omits it)
HUGO_BIN=""
if [ -x "${LOCAL_BIN}" ] && "${LOCAL_BIN}" version 2>/dev/null | grep -q "v${DOWNLOAD_VER}"; then
  HUGO_BIN="${LOCAL_BIN}"
elif [ -x "${CACHE_DIR}/hugo" ] && "${CACHE_DIR}/hugo" version 2>/dev/null | grep -q "v${DOWNLOAD_VER}"; then
  HUGO_BIN="${CACHE_DIR}/hugo"
else
  ARCH="$(detect_arch)"
  mkdir -p "${CACHE_DIR}" "./.hugo_bin"
  TARBALL="hugo_extended_${DOWNLOAD_VER}_linux-${ARCH}.tar.gz"
  URL_DL="https://github.com/gohugoio/hugo/releases/download/v${DOWNLOAD_VER}/${TARBALL}"
  echo "==> Downloading Hugo Extended v${DOWNLOAD_VER} (linux-${ARCH})..."
  curl -fsSL --retry 3 --retry-delay 2 "${URL_DL}" -o "/tmp/${TARBALL}"
  tar -xzf "/tmp/${TARBALL}" -C "${CACHE_DIR}" hugo
  rm -f "/tmp/${TARBALL}"
  chmod +x "${CACHE_DIR}/hugo"
  cp "${CACHE_DIR}/hugo" "${LOCAL_BIN}"
  chmod +x "${LOCAL_BIN}"
  HUGO_BIN="${LOCAL_BIN}"
fi

echo "==> Running build with $("${HUGO_BIN}" version)"
"${HUGO_BIN}" --gc --minify ${BASE_URL_ARGS[@]+"${BASE_URL_ARGS[@]}"}
echo "==> Build complete: ./public/"
