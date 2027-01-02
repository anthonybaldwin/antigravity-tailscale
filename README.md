> [!Warning]
> Tested end-to-end with Claude Code. On Antigravity Remote Agents, `.agents/environment.json` and `scripts/tailscale/install.sh` are verified, while live tailnet join (`TS_AUTHKEY` / `start.sh`) has not yet been end-to-end tested. Use at your own risk.

# Cloud Agent Tailscale

Similar to the [Tailscale integration](https://tailscale.com/blog/codex-cloud-tailscale) offered by [Codex Cloud](https://developers.openai.com/codex/cloud), this connects [Antigravity Remote Agents](https://antigravity.google/docs/remote-agents/) and [Claude Code cloud sessions](https://code.claude.com/docs/en/claude-code-on-the-web) to a [Tailscale](https://tailscale.com/) tailnet as [ephemeral nodes](https://tailscale.com/docs/features/ephemeral-nodes) using [userspace networking](https://tailscale.com/docs/concepts/userspace-networking) (`127.0.0.1:1055` HTTP/SOCKS5 proxy) via [`.agents/environment.json`](./.agents/environment.json) or [`.claude/settings.json`](./.claude/settings.json), [`scripts/tailscale/`](./scripts/tailscale/), and [`AGENTS.md`](./AGENTS.md).

## Tailscale Setup

Example [grants](https://tailscale.com/docs/reference/syntax/grants) policy restricting `tag:cloud-agent` to `100.64.0.10:8080`:

```jsonc
{
  "tagOwners": {
    "tag:cloud-agent": ["autogroup:admin"]
  },
  "grants": [
    {
      "src": ["tag:cloud-agent"],
      "dst": ["100.64.0.10"],
      "ip": ["tcp:8080"]
    }
  ],
  "tests": [
    {
      "src": "tag:cloud-agent",
      "accept": ["100.64.0.10:8080"],
      "deny": ["100.64.0.10:22", "100.64.0.20:443"]
    }
  ]
}
```

Generate a **reusable, ephemeral, pre-authorized** [auth key](https://tailscale.com/docs/features/access-control/auth-keys) tagged `tag:cloud-agent`.

## Environment Configuration

Every environment needs:

- **Environment variable:** `TS_AUTHKEY` — `tskey-auth-...` (see [`.env.example`](./.env.example))
- **Allowed outbound domain:** `*.tailscale.com`

Optionally, to connect an HTTPS MCP server on your tailnet (via [`.agents/mcp_config.json`](./.agents/mcp_config.json) or [`.mcp.json`](./.mcp.json)):

- **Environment variables:** `MCP_URL` and `MCP_TOKEN` (sent as a bearer token)
- **Allowed outbound domain:** `registry.npmjs.org` (Claude Code: **Allow package managers**, on by default; Antigravity Remote Agents: verified that repository `.agents/mcp_config.json` is not auto-loaded yet—call `scripts/tailscale/mcp.sh` or invoke your MCP endpoint directly over `127.0.0.1:1055`, or use [Network Secrets](https://antigravity.google/docs/remote-agents/#network-secrets-and-environment-variables) for proxy-injected headers on HTTPS endpoints)

[`mcp.sh`](./scripts/tailscale/mcp.sh) uses `npx` to download [`mcp-remote`](https://github.com/punkpeye/mcp-remote), a third-party bridge that connects the agent to `MCP_URL` through the Tailscale proxy. It handles `MCP_TOKEN`, so its version is pinned in [`package.json`](./scripts/tailscale/package.json).

Where to set them:

- **Antigravity:** [Project Settings > Environment > Environment variables](https://antigravity.google/docs/remote-agents/#network-secrets-and-environment-variables) and [sandbox](https://antigravity.google/docs/sandbox/) egress
- **Claude Code:** [cloud environment](https://code.claude.com/docs/en/cloud-environments) menu > Edit > Environment variables and Network access

## Verify

Run [`scripts/tailscale/check.sh`](./scripts/tailscale/check.sh):

```bash
./scripts/tailscale/check.sh
./scripts/tailscale/check.sh http://100.64.0.10:8080
```

## License

[MIT](./LICENSE)
