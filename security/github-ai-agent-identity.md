---
title: "Giving My AI Agent Its Own GitHub Identity (Without Giving Up My YubiKey)"
date: 2026-12-19
tags: ["security", "ai"]
image: "/images/security/github-ai-agent-identity.jpg"
---

# Giving My AI Agent Its Own GitHub Identity (Without Giving Up My YubiKey)

If you use AI coding agents like Antigravity, you might want the agent (after your review and explicit confirmation) to file issues, comment on existing threads, inspect CI logs, and propose PRs—including on upstream open-source repositories like `NixOS/nixpkgs` or any other public project.

The "traditional" shortcut is running `gh auth login` on your workstation.

For a long time, I refused to do that. It always felt like a backdoor—and once you actually look at what it grants, it *is* one.

## Why `gh auth login` Breaks My Security Model

I keep my human `git push` over SSH strictly tied to physical hardware touch confirmation—see [SSH Key type ed25519-sk (and ecdsa-sk)](ed25519-sk.md) and [SSH with private keys sealed in TPM](ssh-tpm.md). If malware or a runaway script lands in my home directory, it cannot silently push commits to `main` under my name.

Running `gh auth login` interactively completely undermines that: by default, the browser OAuth flow requests `repo`, `read:org`, and `gist`, and stores a long-lived token locally. That `repo` scope gives full read/write access to *every* public and private repository you own—including pushing to unprotected branches and changing repository settings.

It doesn't grant global user settings like deleting repositories unless extra scopes are requested, so it isn't total account takeover. Still, leaving a broad personal `repo` token on disk blows a giant hole straight through a YubiKey-protected workflow.

## The Three-Way Catch-22 of GitHub Auth

Okay, so don't use `gh auth login`. You might want to use a Fine-Grained PAT or a GitHub App instead, right?

Not so fast. When you actually try to interact with **third-party public repositories**, GitHub's auth model turns into a three-way catch-22:

| Approach | Write on 3rd-party public repos? | Protects personal private repos & `main`? | Honest AI attribution to maintainers? |
| --- | --- | --- | --- |
| `gh auth login` as your human account | Yes | No (broad `repo` OAuth token on disk) | No (looks like you) |
| Fine-Grained PAT as your human account | No (bound to one Resource Owner) | Partial (scoped to selected repos) | No (looks like you) |
| GitHub App | No (must be installed by repo admin) | Yes (1-hour tokens, per-repo install) | Yes (`name[bot]` badge) |
| Dedicated Machine Account | Yes (`repo` PAT bounded by account access) | Yes (owns nothing, zero access to uninvited repos) | Yes (dedicated agent handle & avatar) |

The two surprises that trip most people up:

- **Fine-Grained PATs** are strictly bound to a single *Resource Owner* (your personal account or one org). While they can read public repos, GitHub rejects write operations (filing issues, commenting) on third-party public repos with `403` / `404`.
- **GitHub Apps** are genuinely awesome for repositories *you* control—short-lived 1-hour installation tokens and a verified `[bot]` badge—but an App can only write to repos where an admin has explicitly installed it. You obviously can't install your personal GitHub App on an upstream project like `NixOS/nixpkgs`.

## Enter `@vorburger-agent`

The cleanest solution turns out to be bounding blast radius at the **identity** layer instead of trying to fight token scopes: creating a dedicated GitHub Machine Account.

Meet [`@vorburger-agent`](https://github.com/vorburger-agent) (inspired by Filippo Valsorda's [`@filippo-agent`](https://github.com/filippo-agent) precedent—short, unambiguous, and much cleaner than `*-ai-agent-bot`).

Two important things make this approach rock-solid:

1. **It is explicitly allowed by GitHub's Terms of Service.** Section 3 (*Account Requirements*) allows one free *machine account* per person in addition to one free personal account, as long as a human accepts the terms and takes responsibility for its automated actions.
2. **Zero-Trust permissions by default.** `@vorburger-agent` owns nothing (except its own profile README repo) and has **zero collaborator rights** on any of my public `vorburger/*` repositories. It interacts with my own repos strictly as an external contributor (issues, comments, fork-and-PR). If I ever want it on a private repo, I invite it explicitly per repository. Meanwhile, my human `@vorburger` `git push` remains YubiKey-protected.

You still might want a **Classic PAT** on the machine account (so it can file issues and comment on third-party public repositories), with:

- An **expiration date** (60–90 days, never *No expiration*).
- The **`repo` scope only**—explicitly leaving `workflow`, `admin:*`, `delete_repo`, and `user` unchecked.

Even though a Classic `repo` PAT is broad *relative to the account*, the account itself can't touch my private repos, my `main` branches, or my global settings.

### Honest Attribution Online

Security aside, there's a big social bonus: **transparency**. When `@vorburger-agent` opens an issue or comments on a PR, open-source maintainers immediately know it came from a human-reviewed AI agent acting on my behalf—not directly from my fingers—thanks to the handle, bio, profile README, and a stylized robot avatar clearly derived from my own GitHub photo.

Both blame and credit for everything it posts still go to me (`@vorburger`). Platforms like GitHub don't yet offer first-class personal agent identities out of the box—until they do, a dedicated machine account is about as clean as it gets.

## Respecting Upstream AI Policies

A transparent identity is only half the story—different open-source communities have nuanced, differing rules for AI-assisted contributions. For example, [`NixOS/nixpkgs`'s Automation/AI policy](https://github.com/NixOS/nixpkgs/blob/master/CONTRIBUTING.md#automationai-policy) permits human-reviewed AI-assisted code with an `Assisted-by:` Git commit trailer (explicitly rejecting `Co-authored-by:`), while prohibiting LLM-generated prose in issues, PR descriptions, comments, reviews, and commit bodies. In that case, the agent should provide concise factual bullet points so the human can write in their own words instead of posting directly.

To respect these policies consistently across repositories without repeating instructions in every project, I use a two-part setup:

1. **A public policy registry (`policies.yaml`)** inside [`vorburger-agent/vorburger-agent`](https://github.com/vorburger-agent/vorburger-agent) (linked from its profile `README.md`): human- and machine-readable YAML recording factual repository and organization policies—never a public list of individual users. Because the agent account owns that repository, the agent can update it from any workspace, and maintainers can open an issue or PR there to add their rules or opt out.
2. **A global Agent Skill (`github-agent/SKILL.md`)** in [`aifiles`](https://github.com/vorburger/aifiles), registered globally across every workspace (including third-party repos like `NixOS/nixpkgs`) via a version-controlled `~/.gemini/config/skills.json` in [`dotfiles`](https://github.com/vorburger/dotfiles). Before posting or preparing commits, the skill tells the agent to check `policies.yaml`—and if a repository isn't listed yet, inspect its `CONTRIBUTING.md`, `AI_POLICY.md`, and PR template first and offer to record what it found.

## Going Further (Local Hardening)

If you're curious how I actually store, inject, and monitor the machine account's PAT without leaving plaintext tokens on disk (and why I removed the `gh` CLI entirely on my machines), see the companion post and reference docs:

- [Hardening GitHub MCP on NixOS with ragenix and systemd](github-mcp-nixos-hardening.md)
- [nixfiles.vorburger.ch/reference/github-mcp/](https://nixfiles.vorburger.ch/reference/github-mcp/)

## Final Thought

Spending 15 minutes setting up a dedicated agent account gives you the best of both worlds: your AI agent can genuinely help participate on GitHub (even upstream), your personal repositories and YubiKey-protected `git push` stay completely untouched, and every maintainer sees honestly who—and what—is speaking.
