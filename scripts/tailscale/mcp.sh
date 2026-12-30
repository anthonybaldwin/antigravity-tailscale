#!/usr/bin/env bash
# Bridges the tailnet MCP server at MCP_URL to stdio through the local proxy, authenticating with MCP_TOKEN.

set -euo pipefail

export PATH="${HOME}/.local/bin:${PATH}"

SOCKET_PATH="/tmp/tailscaled.sock"
PROXY_URL="http://127.0.0.1:1055"

if [ -z "${MCP_URL:-}" ] || [ -z "${MCP_TOKEN:-}" ]; then
  echo "[tailscale-mcp] MCP_URL or MCP_TOKEN is not set; skipping." >&2
  exit 0
fi

# start.sh may still be connecting.
CONNECTED=0
for _ in $(seq 1 60); do
  if tailscale --socket="${SOCKET_PATH}" status >/dev/null 2>&1; then
    CONNECTED=1
    break
  fi
  sleep 1
done

if [ "${CONNECTED}" -ne 1 ]; then
  echo "[tailscale-mcp] Error: Tailscale is not connected." >&2
  exit 1
fi

# Dependabot updates the version in package.json.
VERSION="$(node -p 'require(process.argv[1]).dependencies["mcp-remote"]' "$(cd "$(dirname "$0")" && pwd)/package.json")"

# Only mcp-remote uses the proxy, not npx. It expands MCP_TOKEN itself, keeping it out of the process list.
exec npx -y --package="mcp-remote@${VERSION}" -- \
  env HTTPS_PROXY="${PROXY_URL}" https_proxy="${PROXY_URL}" NO_PROXY= no_proxy= \
  mcp-remote "${MCP_URL}" --transport http-only --enable-proxy --no-oauth \
  --header 'Authorization: Bearer ${MCP_TOKEN}'
