# Azure Arc Lab — Onboarding Hybrid Servers

Hands-on lab onboarding three on-premises servers to **Azure Arc**, running as Hyper-V VMs on a single laptop:

| Hostname | OS | Role |
|---|---|---|
| `arc-linux-server` | Ubuntu Server 24.04.5 LTS | Linux server |
| `arc-win-server` | Windows Server 2022 (Server Core) | Windows server |
| `arc-sql-server` | Windows Server 2022 (Server Core) + SQL Server 2022 Developer | SQL Server |

Each server is onboarded **twice**:

1. **One at a time:** interactive onboarding script generated from the Azure portal (device-code sign-in).
2. **All at once:** a non-interactive script using a **service principal**, the at-scale method.

## Architecture

```
 Laptop (Windows 11 + Hyper-V)                          Azure
 ┌───────────────────────────────┐              ┌──────────────────────────────┐
 │ Default Switch (NAT)          │              │ Resource Group               │
 │  ├─ arc-linux  [azcmagent] ───┼── HTTPS 443 ─▶│  ├─ Machine - Azure Arc      │
 │  ├─ arc-win    [azcmagent] ───┼── outbound ──▶│  ├─ Machine - Azure Arc      │
 │  └─ arc-sql    [azcmagent] ───┼── only ──────▶│  ├─ Machine - Azure Arc      │
 │                [SQL ext]      │              │  └─ SQL Server - Azure Arc   │
 └───────────────────────────────┘              └──────────────────────────────┘
```

No inbound ports are opened. The agent only makes outbound HTTPS (443) connections to Azure.

## Documentation

| # | Phase | Status |
|---|---|---|
| 00 | [Core concepts and business value](docs/00-concepts.md) | Done |
| 01 | [Lab setup: Hyper-V on Windows 11 Home and ISOs](docs/01-lab-setup.md) | Done |
| 02 | [Creating the VMs](docs/02-vms.md) | Done |
| 03 | [Onboarding: one server at a time](docs/03-onboard-single.md) | Done |
| 04 | [Onboarding at scale (service principal)](docs/04-onboard-scale.md) | Done |
| 05 | [Arc-enabled SQL Server](docs/05-arc-sql.md) | Planned |
| 06 | [Troubleshooting log](docs/06-troubleshooting.md) | Ongoing |

## Repository layout

```
docs/              Step-by-step write-up for each phase
docs/screenshots/  Evidence for each step, named <phase>-<short-name>.png
scripts/           Every script used in the lab
```

## Security notes

- Service principal secrets live **outside** the repo (`secrets/` is git-ignored). Never commit them.
- Subscription ID, service principal client ID and account emails are blacked out in screenshots. The tenant ID is still visible in some URL bars; tenant IDs are not secret, since they can be looked up publicly from the domain.

## Lab host

Windows 11 Home · Intel i5-1135G7 (4C/8T) · 8 GB RAM · VMs stored on `D:\HyperV\VMs`
