> [!Warning]
> This has not been tested. Use at your own risk.

# Antigravity Tailscale

Similar to the [Tailscale integration](https://tailscale.com/blog/codex-cloud-tailscale) offered by [Codex Cloud](https://developers.openai.com/codex/cloud), this connects [Antigravity Remote Agents](https://antigravity.google/docs/remote-agents/) to a [Tailscale](https://tailscale.com/) tailnet using [userspace networking](https://tailscale.com/docs/concepts/userspace-networking) (`127.0.0.1:1055` HTTP/SOCKS5 proxy) via [`.agents/environment.json`](./.agents/environment.json), [`scripts/tailscale/`](./scripts/tailscale/), and [`AGENTS.md`](./AGENTS.md).

## Tailscale Setup

Example [ACL policy](https://tailscale.com/docs/features/access-control/acls) restricting `tag:antigravity-agent` to `100.64.0.10:8080`:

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

Generate a **reusable, ephemeral, pre-authorized** [auth key](https://tailscale.com/docs/features/access-control/auth-keys) tagged `tag:antigravity-agent`.

## Antigravity Configuration

Set under [**Project Settings > Environment > Environment variables**](https://antigravity.google/docs/remote-agents/#network-secrets-and-environment-variables):

- `TS_AUTHKEY` — `tskey-auth-...` (see [`.env.example`](./.env.example))

Outbound [sandbox](https://antigravity.google/docs/sandbox/) egress must allow `pkgs.tailscale.com` and `*.tailscale.com`.

## Verify

Run [`scripts/tailscale/check.sh`](./scripts/tailscale/check.sh):

```bash
./scripts/tailscale/check.sh
./scripts/tailscale/check.sh http://100.64.0.10:8080
```

## License

[MIT](./LICENSE)
