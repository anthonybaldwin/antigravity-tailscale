#!/usr/bin/env bash
# Bridges the tailnet MCP server at MCP_URL to stdio through the local proxy, authenticating with MCP_TOKEN.

set -euo pipefail

export PATH="${HOME}/.local/bin:${PATH}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOCKET_PATH="/tmp/tailscaled.sock"
PROXY_URL="http://127.0.0.1:1055"

# Support literal-env MCP configs (e.g. .agents/mcp_config.json) via MCP_TOKEN_VAR.
RESOLVED_TOKEN="${MCP_TOKEN:-}"
if [ -z "${RESOLVED_TOKEN}" ] && [ -n "${MCP_TOKEN_VAR:-}" ]; then
  if [[ "${MCP_TOKEN_VAR}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
    RESOLVED_TOKEN="${!MCP_TOKEN_VAR:-}"
  fi
fi

if [ -z "${MCP_URL:-}" ] || [ -z "${RESOLVED_TOKEN}" ]; then
  echo "[tailscale-mcp] MCP_URL or token is not set; skipping." >&2
  exit 0
fi

# Ensure tailscaled is started even if MCP initializes before background terminals.
if ! tailscale --socket="${SOCKET_PATH}" status >/dev/null 2>&1; then
  if [ -n "${TS_AUTHKEY:-}" ] && [ -x "${SCRIPT_DIR}/start.sh" ]; then
    "${SCRIPT_DIR}/start.sh" --background >&2 || true
  fi
fi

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

LOCAL_BIN="${SCRIPT_DIR}/node_modules/.bin/mcp-remote"
if [ -x "${LOCAL_BIN}" ]; then
  exec env MCP_TOKEN="${RESOLVED_TOKEN}" HTTPS_PROXY="${PROXY_URL}" https_proxy="${PROXY_URL}" NO_PROXY= no_proxy=     "${LOCAL_BIN}" "${MCP_URL}" --transport http-only --enable-proxy --no-oauth     --header 'Authorization: Bearer ${MCP_TOKEN}'
fi

# Dependabot updates the version in package.json.
VERSION="$(node -p 'require(process.argv[1]).dependencies["mcp-remote"]' "${SCRIPT_DIR}/package.json")"

# Only mcp-remote uses the proxy, not npx. It expands MCP_TOKEN itself, keeping it out of the process list.
exec npx -y --package="mcp-remote@${VERSION}" --   env MCP_TOKEN="${RESOLVED_TOKEN}" HTTPS_PROXY="${PROXY_URL}" https_proxy="${PROXY_URL}" NO_PROXY= no_proxy=   mcp-remote "${MCP_URL}" --transport http-only --enable-proxy --no-oauth   --header 'Authorization: Bearer ${MCP_TOKEN}'
