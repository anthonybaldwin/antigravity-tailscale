#!/usr/bin/env bash
# Starts tailscaled in userspace-networking mode and joins the tailnet using TS_AUTHKEY.
# Exposes local SOCKS5 and HTTP outbound proxies on localhost:1055 and logs out cleanly on exit.

set -euo pipefail

# Never enable xtrace in this script so TS_AUTHKEY cannot be echoed to logs.
set +x

export PATH="${HOME}/.local/bin:${PATH}"

STATE_DIR="/tmp/tailscale-state"
SOCKET_PATH="/tmp/tailscaled.sock"
PROXY_ADDR="localhost:1055"

if [ -z "${TS_AUTHKEY:-}" ]; then
  cat <<'EOF'
[tailscale-start] TS_AUTHKEY is not set; skipping Tailscale startup.
Configure TS_AUTHKEY in your environment's settings (see README.md).
EOF
  exit 0
fi

if ! command -v tailscaled >/dev/null 2>&1 || ! command -v tailscale >/dev/null 2>&1; then
  cat >&2 <<'EOF'
[tailscale-start] Error: tailscale/tailscaled binaries not found on PATH or in $HOME/.local/bin.
Run ./scripts/tailscale/install.sh first (and verify outbound egress to pkgs.tailscale.com is allowed).
EOF
  exit 1
fi

# With --background, rerun detached and return once connected; no-op if already running.
if [ "${1:-}" = "--background" ]; then
  if pgrep -x tailscaled >/dev/null; then
    exit 0
  fi
  LOG_PATH="/tmp/tailscale-start.log"
  setsid "$0" >"${LOG_PATH}" 2>&1 </dev/null &
  START_PID=$!
  for _ in $(seq 1 45); do
    if tailscale --socket="${SOCKET_PATH}" status >/dev/null 2>&1; then
      echo "[tailscale-start] Connected to tailnet."
      exit 0
    fi
    kill -0 "${START_PID}" 2>/dev/null || break
    sleep 1
  done
  echo "[tailscale-start] Error: Tailscale did not connect; see ${LOG_PATH}." >&2
  exit 1
fi

TAILSCALED_PID=""
CLEANED_UP=0

cleanup() {
  if [ "${CLEANED_UP}" -eq 1 ]; then
    return
  fi
  CLEANED_UP=1

  if [ -S "${SOCKET_PATH}" ]; then
    echo "[tailscale-start] Logging out ephemeral Tailscale node..."
    tailscale --socket="${SOCKET_PATH}" logout || true
  fi

  if [ -n "${TAILSCALED_PID}" ] && kill -0 "${TAILSCALED_PID}" 2>/dev/null; then
    kill "${TAILSCALED_PID}" 2>/dev/null || true
    wait "${TAILSCALED_PID}" 2>/dev/null || true
  fi

  rm -f "${SOCKET_PATH}"
  rm -rf "${STATE_DIR}"
}

trap cleanup EXIT
trap 'exit 0' INT TERM

rm -f "${SOCKET_PATH}"
mkdir -p "${STATE_DIR}"
chmod 700 "${STATE_DIR}"

NODE_SUFFIX="$(hostname | tr -cd '[:alnum:]-' | cut -c1-12)"
if [ -z "${NODE_SUFFIX}" ]; then
  NODE_SUFFIX="agent"
fi
NODE_HOSTNAME="cloud-agent-${NODE_SUFFIX}"

echo "[tailscale-start] Starting tailscaled in userspace-networking mode (proxy: ${PROXY_ADDR})..."
if command -v setsid >/dev/null 2>&1; then
  setsid tailscaled \
    --tun=userspace-networking \
    --statedir="${STATE_DIR}" \
    --socket="${SOCKET_PATH}" \
    --socks5-server="${PROXY_ADDR}" \
    --outbound-http-proxy-listen="${PROXY_ADDR}" &
else
  tailscaled \
    --tun=userspace-networking \
    --statedir="${STATE_DIR}" \
    --socket="${SOCKET_PATH}" \
    --socks5-server="${PROXY_ADDR}" \
    --outbound-http-proxy-listen="${PROXY_ADDR}" &
fi
TAILSCALED_PID=$!

# Wait up to 10 seconds for the local control socket to become ready.
SOCKET_READY=0
for _ in $(seq 1 20); do
  if ! kill -0 "${TAILSCALED_PID}" 2>/dev/null; then
    echo "[tailscale-start] Error: tailscaled exited prematurely before creating ${SOCKET_PATH}." >&2
    exit 1
  fi
  if [ -S "${SOCKET_PATH}" ]; then
    SOCKET_READY=1
    break
  fi
  sleep 0.5
done

if [ "${SOCKET_READY}" -ne 1 ]; then
  echo "[tailscale-start] Error: timed out waiting for ${SOCKET_PATH}." >&2
  exit 1
fi

echo "[tailscale-start] Authenticating node as '${NODE_HOSTNAME}'..."
if ! tailscale --socket="${SOCKET_PATH}" up \
  --timeout=30s \
  --authkey="${TS_AUTHKEY}" \
  --hostname="${NODE_HOSTNAME}" \
  --accept-dns=false; then
  cat >&2 <<'EOF'
[tailscale-start] Error: failed to connect to Tailscale (not retrying).
Possible causes:
  1. Sandbox egress controls blocked outbound connections to Tailscale coordination/DERP servers
     (see README.md). Check your environment's allowed egress hosts.
  2. TS_AUTHKEY is invalid, expired, revoked, or its tag (e.g., tag:cloud-agent) is not
     defined in your tailnet's ACL tagOwners policy.
EOF
  exit 1
fi

echo "[tailscale-start] Connected to tailnet as '${NODE_HOSTNAME}'."
echo "[tailscale-start] Local HTTP proxy:   http://127.0.0.1:1055"
echo "[tailscale-start] Local SOCKS5 proxy: socks5h://127.0.0.1:1055"

# Keep foreground terminal alive while tailscaled runs so the EXIT/INT/TERM logout trap executes on shutdown.
wait "${TAILSCALED_PID}"
