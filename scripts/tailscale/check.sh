#!/usr/bin/env bash
# Prints userspace Tailscale status and optionally probes a target URL via local proxy 127.0.0.1:1055.

set -euo pipefail

export PATH="${HOME}/.local/bin:${PATH}"

SOCKET_PATH="/tmp/tailscaled.sock"
HTTP_PROXY_URL="http://127.0.0.1:1055"
SOCKS_PROXY_URL="socks5h://127.0.0.1:1055"
TARGET_URL="${1:-}"

if ! command -v tailscale >/dev/null 2>&1; then
  echo "[tailscale-check] Error: tailscale binary not found. Run ./scripts/tailscale/install.sh first." >&2
  exit 1
fi

if [ ! -S "${SOCKET_PATH}" ]; then
  echo "[tailscale-check] Error: ${SOCKET_PATH} not found. Ensure scripts/tailscale/start.sh is running." >&2
  exit 1
fi

echo "=== Tailscale Status ==="
tailscale --socket="${SOCKET_PATH}" status

if [ -z "${TARGET_URL}" ]; then
  exit 0
fi

probe_via_proxy() {
  local proxy_url="$1"
  curl -sS -o /dev/null \
    -w "%{http_code}" \
    --proxy "${proxy_url}" \
    --noproxy "" \
    --connect-timeout 10 \
    --max-time 20 \
    "${TARGET_URL}"
}

echo ""
echo "=== Testing Connectivity ==="
echo "Target: ${TARGET_URL}"

if HTTP_CODE="$(probe_via_proxy "${HTTP_PROXY_URL}" 2>/dev/null)" && [ "${HTTP_CODE}" != "000" ]; then
  echo "[tailscale-check] OK: reached ${TARGET_URL} via HTTP proxy (${HTTP_PROXY_URL}) — HTTP ${HTTP_CODE}."
  exit 0
fi

echo "[tailscale-check] HTTP proxy attempt did not succeed; retrying with SOCKS5h fallback (${SOCKS_PROXY_URL})..."

if HTTP_CODE="$(probe_via_proxy "${SOCKS_PROXY_URL}")" && [ "${HTTP_CODE}" != "000" ]; then
  echo "[tailscale-check] OK: reached ${TARGET_URL} via SOCKS5h proxy (${SOCKS_PROXY_URL}) — HTTP ${HTTP_CODE}."
  exit 0
fi

cat >&2 <<EOF
[tailscale-check] Error: could not reach ${TARGET_URL} via ${HTTP_PROXY_URL} or ${SOCKS_PROXY_URL}.
Check that the target host is online in 'tailscale status' above and your Tailscale ACL permits tag:cloud-agent to reach its IP and port.
EOF
exit 1
