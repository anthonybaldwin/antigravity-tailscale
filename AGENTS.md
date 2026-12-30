## Tailscale Access

`tailscaled` runs in userspace networking mode in the background with a local proxy on `127.0.0.1:1055`.

- Route requests to private tailnet hosts (`100.64.0.0/10` or MagicDNS) via `ALL_PROXY=socks5h://127.0.0.1:1055` or `HTTP_PROXY=http://127.0.0.1:1055`, clearing any inherited `HTTPS_PROXY`/`NO_PROXY` (and lowercase) for that command.
- Run `./scripts/tailscale/check.sh [url]` to verify tailnet status and connectivity.
- Never print, log, or inspect `$TS_AUTHKEY`, `$MCP_TOKEN`, or `/tmp/tailscale-state`.
