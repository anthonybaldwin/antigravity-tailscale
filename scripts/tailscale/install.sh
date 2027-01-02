#!/usr/bin/env bash
# Idempotently installs static Linux tailscale and tailscaled binaries into $HOME/.local/bin.

set -euo pipefail

INSTALL_DIR="${HOME}/.local/bin"
PKGS_BASE_URL="https://pkgs.tailscale.com/stable"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

preinstall_mcp_remote() {
  if [ -f "${SCRIPT_DIR}/package.json" ] && [ ! -x "${SCRIPT_DIR}/node_modules/.bin/mcp-remote" ]; then
    if command -v npm >/dev/null 2>&1; then
      echo "[tailscale-install] Pre-installing mcp-remote in ${SCRIPT_DIR}..."
      npm --prefix "${SCRIPT_DIR}" install --no-audit --no-fund --silent >/dev/null 2>&1 || true
    fi
  fi
}

ensure_path_configured() {
  local bashrc="${HOME}/.bashrc"
  local export_line='export PATH="$HOME/.local/bin:$PATH"'

  if [ -f "${bashrc}" ]; then
    if ! grep -Fq '/.local/bin' "${bashrc}" 2>/dev/null; then
      printf '\n# Added by scripts/tailscale/install.sh\n%s\n' "${export_line}" >> "${bashrc}"
    fi
  fi
}

if [ -x "${INSTALL_DIR}/tailscale" ] && [ -x "${INSTALL_DIR}/tailscaled" ]; then
  ensure_path_configured
  preinstall_mcp_remote
  echo "[tailscale-install] tailscale and tailscaled already installed in ${INSTALL_DIR}."
  exit 0
fi

if command -v tailscale >/dev/null 2>&1 && command -v tailscaled >/dev/null 2>&1; then
  preinstall_mcp_remote
  echo "[tailscale-install] tailscale and tailscaled already available on PATH."
  exit 0
fi

OS="$(uname -s)"
if [ "${OS}" != "Linux" ]; then
  echo "[tailscale-install] Error: unsupported operating system '${OS}' (expected Linux)." >&2
  exit 1
fi

RAW_ARCH="$(uname -m)"
case "${RAW_ARCH}" in
  x86_64|amd64)
    TS_ARCH="amd64"
    ;;
  aarch64|arm64)
    TS_ARCH="arm64"
    ;;
  *)
    echo "[tailscale-install] Error: unsupported CPU architecture '${RAW_ARCH}' (expected amd64 or arm64)." >&2
    exit 1
    ;;
esac

print_egress_diagnostic() {
  cat >&2 <<EOF
[tailscale-install] Error: unable to reach ${PKGS_BASE_URL}.
Outbound HTTPS access to pkgs.tailscale.com may be blocked by sandbox egress controls.
Ensure your environment permits outbound traffic to:
  - *.tailscale.com (binary download, coordination & DERP relays)
EOF
}

TARBALL=""
if [ -n "${TAILSCALE_VERSION:-}" ]; then
  TARBALL="tailscale_${TAILSCALE_VERSION}_${TS_ARCH}.tgz"
else
  if ! METADATA_JSON="$(curl -fsSL --connect-timeout 10 --max-time 30 "${PKGS_BASE_URL}/?mode=json" 2>/dev/null)"; then
    print_egress_diagnostic
    exit 1
  fi

  if command -v jq >/dev/null 2>&1; then
    TARBALL="$(printf '%s' "${METADATA_JSON}" | jq -r --arg arch "${TS_ARCH}" '.Tarballs[$arch] // empty' 2>/dev/null || true)"
  fi

  if [ -z "${TARBALL}" ]; then
    if ! INDEX_HTML="$(curl -fsSL --connect-timeout 10 --max-time 30 "${PKGS_BASE_URL}/" 2>/dev/null)"; then
      print_egress_diagnostic
      exit 1
    fi
    TARBALL="$(printf '%s' "${INDEX_HTML}" | grep -Eo "tailscale_[0-9]+\.[0-9]+\.[0-9]+_${TS_ARCH}\.tgz" | head -n 1 || true)"
  fi
fi

if [ -z "${TARBALL}" ]; then
  echo "[tailscale-install] Error: could not determine latest stable Tailscale tarball for ${TS_ARCH}." >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

TARBALL_URL="${PKGS_BASE_URL}/${TARBALL}"
SHA256_URL="${TARBALL_URL}.sha256"

echo "[tailscale-install] Downloading ${TARBALL} (${TS_ARCH})..."
if ! curl -fsSL --connect-timeout 10 --max-time 120 -o "${TMP_DIR}/${TARBALL}" "${TARBALL_URL}"; then
  print_egress_diagnostic
  exit 1
fi

if command -v sha256sum >/dev/null 2>&1; then
  if curl -fsSL --connect-timeout 10 --max-time 30 -o "${TMP_DIR}/${TARBALL}.sha256" "${SHA256_URL}"; then
    EXPECTED_SHA256="$(awk '{print $1}' "${TMP_DIR}/${TARBALL}.sha256")"
    ACTUAL_SHA256="$(sha256sum "${TMP_DIR}/${TARBALL}" | awk '{print $1}')"
    if [ -n "${EXPECTED_SHA256}" ] && [ "${EXPECTED_SHA256}" != "${ACTUAL_SHA256}" ]; then
      echo "[tailscale-install] Error: SHA-256 checksum mismatch for ${TARBALL}." >&2
      exit 1
    fi
  fi
fi

tar -xzf "${TMP_DIR}/${TARBALL}" -C "${TMP_DIR}"

EXTRACTED_DIR="$(find "${TMP_DIR}" -mindepth 1 -maxdepth 1 -type d -name "tailscale_*_${TS_ARCH}" | head -n 1)"
if [ -z "${EXTRACTED_DIR}" ] || [ ! -f "${EXTRACTED_DIR}/tailscale" ] || [ ! -f "${EXTRACTED_DIR}/tailscaled" ]; then
  echo "[tailscale-install] Error: extracted archive did not contain tailscale and tailscaled binaries." >&2
  exit 1
fi

mkdir -p "${INSTALL_DIR}"
install -m 0755 "${EXTRACTED_DIR}/tailscale" "${INSTALL_DIR}/tailscale"
install -m 0755 "${EXTRACTED_DIR}/tailscaled" "${INSTALL_DIR}/tailscaled"
ensure_path_configured

echo "[tailscale-install] Installed $("${INSTALL_DIR}/tailscale" --version | head -n 1) to ${INSTALL_DIR}."

preinstall_mcp_remote
