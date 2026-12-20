---
image: "/images/linux/nix/monitoring.jpg"
title: "Declarative NixOS Monitoring and Alerting with Prometheus, Grafana, and ntfy"
date: 2026-12-20
tags: ["linux", "nix", "monitoring"]
---

# Declarative NixOS Monitoring and Alerting with Prometheus, Grafana, and ntfy

I recently [leveled up the monitoring and alerting on my NixOS infrastructure](https://nixfiles.vorburger.ch/reference/monitoring/). Everything — from metrics exporters and curated Grafana dashboards to build-time unit-tested Prometheus alert rules and self-hosted mobile push notifications — is declared in Nix and managed in Git.

## How It Works

### 1. Metrics Exporters Everywhere

Every host enables a shared `metrics-exporter` NixOS module that bundles:

- **[`node-exporter`](https://github.com/prometheus/node_exporter)** for OS metrics, `hwmon` temperatures and fans, and AMD GPU (`--collector.drm`) stats
- **[`process-exporter`](https://github.com/ncabatoff/process-exporter)** for per-process CPU, memory, and disk I/O
- **[`smartctl-exporter`](https://github.com/prometheus-community/smartctl_exporter)**, **[`zfs-exporter`](https://github.com/pdf/zfs_exporter)**, and **[`wireguard-exporter`](https://github.com/MindFlavor/prometheus_wireguard_exporter)**

### 2. Curated Dashboards-as-Code Behind Passkey SSO

Instead of clicking around in the Grafana UI (or drowning in giant generic dashboards), Grafana is provisioned declaratively in Nix with 9 focused dashboards. Grafana sits behind Caddy with Tinyauth + Pocket ID Passkey SSO.

#### Home

Health summary strip, compute, network, storage overview, and uptime panels:

![Grafana Home dashboard showing the health strip, compute, network, storage, and uptime panels](/images/linux/nix/nixos-monitoring-home.png)

#### Alerts

Firing and pending alert counts, active silences, notifications sent, active alerts list, and alert state timeline:

![Grafana Alerts dashboard showing firing/pending alert counts, active silences, active alerts, and alert state timeline](/images/linux/nix/nixos-monitoring-alerts.png)

#### Systemd

System state, failed and transitioning units:

![Grafana Systemd dashboard showing system state, failed units, and transitioning units](/images/linux/nix/nixos-monitoring-systemd.png)

#### Processes & Disk I/O

Top processes by disk I/O, CPU, and RSS memory:

![Grafana Processes & Disk I/O dashboard showing top processes by disk I/O, CPU, RSS memory, and open FDs](/images/linux/nix/nixos-monitoring-processes.png)

#### Temperatures & AMD GPU

CPU, GPU, NVMe, and SATA temperatures, fan speeds, plus `nvtop`-style AMD GPU busy %, VRAM, power, and clocks:

![Grafana Temperatures & AMD GPU dashboard showing CPU/GPU/disk temperatures, fan speeds, GPU busy %, VRAM, power, and clocks](/images/linux/nix/nixos-monitoring-hardware.png)

#### ZFS & Storage

Pool health, capacity, ARC hit ratio, and SMART disk health summary:

![Grafana ZFS & Storage dashboard showing pool health, capacity, ARC hit ratio, and SMART disk health](/images/linux/nix/nixos-monitoring-zfs.png)

#### CVE Security Report

Daily scan status, active vulnerabilities by severity and actionability over time, and per-host breakdown:

![Grafana CVE Security Report dashboard showing scan status, active CVEs by severity/actionability, and per-host breakdown](/images/linux/nix/nixos-monitoring-cve.png)

#### Prometheus

Meta-monitoring of TSDB size vs. retention cap, WAL footprint, active series, and scrape health:

![Grafana Prometheus meta-monitoring dashboard showing TSDB size vs. retention cap, WAL footprint, active series, and scrape health](/images/linux/nix/nixos-monitoring-prometheus.png)

### 3. Build-Time Tested Alerts and Sovereign Push Notifications

I chose **Prometheus alert rules + Alertmanager** over Grafana Unified Alerting so the rules stay compact, UI-independent (ready if I ever try [Perses](https://perses.dev)), and **statically validated and unit-tested at Nix build time** via `promtool check rules`, `promtool test rules`, and `amtool check-config` during `nix flake check`.

Alerts currently cover failed systemd units, ZFS/SMART health, low disk space, hardware temperatures, CVE escalations (new criticals or fixable highs over 24h), and Prometheus TSDB health.

For push notifications, Alertmanager sends webhooks through `alertmanager-ntfy` to a self-hosted **`ntfy`** server:

- **Private and least-privilege:** reachable only over LAN and WireGuard, `deny-all` by default, with a write-only Bearer token for Alertmanager
- **Clean UX:** each alert updates in place per episode (`X-Sequence-ID`) and tapping a notification deep-links straight to the matching Grafana dashboard (`X-Click`)
- **No Google Play Services / FCM:** the F-Droid `ntfy` app connects directly over WebSockets

![ntfy push notification on phone / web UI showing an alert linking back to Grafana](/images/linux/nix/nixos-monitoring-ntfy.png)

## Details and NixOS Configuration

For the full architecture, trade-offs (including why Prometheus + Alertmanager over Grafana alerting, `ntfy` over Gotify/Pushover, and vanilla Prometheus vs. Thanos/VictoriaMetrics), see the full reference documentation at <https://nixfiles.vorburger.ch/reference/monitoring>.
