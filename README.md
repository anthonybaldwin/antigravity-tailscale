> [!Warning]
> This has not been tested. Use at your own risk.

# Antigravity Tailscale

Connects Google Antigravity Remote Agents to a Tailscale tailnet using userspace networking (`127.0.0.1:1055` HTTP/SOCKS5 proxy).

## Tailscale Setup

Example ACL policy restricting `tag:antigravity-agent` to `100.64.0.10:8080`:

```jsonc
{
  "tagOwners": {
    "tag:antigravity-agent": ["autogroup:admin"]
  },
  "acls": [
    {
      "action": "accept",
      "src": ["tag:antigravity-agent"],
      "dst": ["100.64.0.10:8080"]
    }
  ],
  "tests": [
    {
      "src": "tag:antigravity-agent",
      "accept": ["100.64.0.10:8080"],
      "deny": ["100.64.0.10:22", "100.64.0.20:443"]
    }
  ]
}
```

Generate a **reusable, ephemeral, pre-authorized** auth key tagged `tag:antigravity-agent`.

## Antigravity Configuration

Set under **Project Settings > Environment > Environment variables**:

- `TS_AUTHKEY` — `tskey-auth-...`

Outbound sandbox egress must allow `pkgs.tailscale.com` and `*.tailscale.com`.

## Verify

```bash
./scripts/tailscale/check.sh
./scripts/tailscale/check.sh http://100.64.0.10:8080
```

## License

[MIT](./LICENSE)
