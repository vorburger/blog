---
title: "Hardening GitHub MCP on NixOS with ragenix and systemd"
date: 2026-12-19
tags: ["security", "nix", "ai"]
image: "/images/security/github-mcp-nixos-hardening.jpg"
---

# Hardening GitHub MCP on NixOS with ragenix and systemd

In [Giving My AI Agent Its Own GitHub Identity (Without Giving Up My YubiKey)](github-ai-agent-identity.md), I explained why I created [`@vorburger-agent`](https://github.com/vorburger-agent) instead of running `gh auth login` under my personal account.

This companion post documents the NixOS-specific implementation and local cleanup behind it—also maintained as living reference docs at [nixfiles.vorburger.ch/reference/github-mcp/](https://nixfiles.vorburger.ch/reference/github-mcp/).

## Consolidating on One Auditable Surface

Before this cleanup, I had two overlapping GitHub surfaces lying around:

- The `gh` CLI (plus an unused hourly `gh-triage` systemd timer) in my `dotfiles`.
- A remote GitHub MCP entry (`https://api.githubcopilot.com/mcp/`) in VS Code's `mcp.json`, separate from Antigravity's local MCP setup.

To keep everything clean and auditable across [`nixfiles`](https://github.com/vorburger/nixfiles) and [`dotfiles`](https://github.com/vorburger/dotfiles/commit/525af85`), I:

- **Removed `gh` CLI** and `gh-triage` from `dotfiles` (and Debian's `apt-install.sh`).
- **Removed the remote GitHub MCP entry** from VS Code's `mcp.json`, so there's no accidental side-channel authenticated as `@vorburger`.
- **Standardized solely on Antigravity's local stdio `github-mcp-server`**, configured declaratively in [`modules/tools/antigravity.nix`](https://github.com/vorburger/nixfiles/blob/main/modules/tools/antigravity.nix).

## Zero Plaintext PAT on Persistent Disk

Previously, my Home Manager activation script used `jq` to template the decrypted PAT straight into `~/.gemini/config/mcp_config.json`. Even with `chmod 600`, that meant writing a plaintext token to persistent disk.

Now, `mcp_config.json` contains **zero secrets** and launches a small `pkgs.writeShellApplication` wrapper that reads the `ragenix`-decrypted token directly from tmpfs RAM at startup:

```nix
githubMcpWrapper = pkgs.writeShellApplication {
  name = "github-mcp-server-wrapper";
  runtimeInputs = [
    pkgs.coreutils
    pkgs.github-mcp-server
  ];
  text = ''
    secret_file="/run/secrets/github-mcp-pat"
    if [ ! -r "$secret_file" ]; then
      echo "Error: $secret_file is missing or unreadable (is ragenix configured on this host?)" >&2
      exit 1
    fi
    GITHUB_PERSONAL_ACCESS_TOKEN="$(tr -d '\n\r ' < "$secret_file")"
    export GITHUB_PERSONAL_ACCESS_TOKEN
    export GITHUB_TOOLSETS="default,actions,discussions"
    exec github-mcp-server stdio "$@"
  '';
};
```

Enabling `GITHUB_TOOLSETS="default,actions,discussions"` also lets the agent inspect GitHub Actions workflow runs and Discussions alongside issues and PRs—covering nearly everything I ever wanted from `gh`.

## Proactive PAT Expiration Monitoring

Expiring PATs are great right up until one silently expires and you only notice weeks later on a `401 Bad credentials`. I solved that with three lightweight layers:

1. **GitHub expiry emails** sent to a forwarded alias (`github-agent@vorburger.ch`).
2. **A daily systemd user timer** (`github-mcp-pat-expiry-check.timer`) that passes the token to `curl` over stdin (`--config -`, so it never shows up in `/proc/<pid>/cmdline`), parses the `github-authentication-token-expiration` response header, fires a `notify-send` alert, and exits `1` (visible in `systemctl --user --failed`) when `HTTP 401` or `<= 14 days` remain:

```bash
headers="$(
  printf 'header = "Authorization: Bearer %s"\n' "$pat" \
    | curl -sS -D - -o /dev/null --max-time 15 --config - https://api.github.com/user
)"
expiry="$(
  printf '%s\n' "$headers" \
    | tr -d '\r' \
    | { grep -i '^github-authentication-token-expiration:' || true; } \
    | head -n1 \
    | sed 's/^[^:]*:[[:space:]]*//'
)"
```

3. **An explicit `AGENTS.md` rule** instructing AI agents to always ask for confirmation before posting anything on GitHub, never ask me to run `gh auth login`, and immediately flag `401 Bad credentials` with the exact `ragenix -e secrets/encrypted/github-mcp-pat.age && nh os switch .` rotation command.

Testing it live right after switching on `titan`:

```text
GitHub MCP PAT OK (59 days remaining; expires 2027-02-17 16:30:03 UTC).
```

And calling `github.get_me` from Antigravity returns `vorburger-agent`, with zero `gh` auth and zero plaintext GitHub tokens anywhere on persistent disk.
