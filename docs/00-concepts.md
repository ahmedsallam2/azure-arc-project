# 00 — Core Concepts and Business Value

## What is Azure Arc?

Azure Arc lets a server running **outside Azure** (on-premises, Hyper-V, VMware, AWS, GCP) appear inside Azure as a normal **Azure resource**, managed the same way as an Azure VM.

The server **stays where it is**, so nothing is migrated. Only the **management plane** (control plane) moves to Azure.

## Connected Machine agent (`azcmagent`)

The agent is installed on every server. It has three components:

| Component | What it does |
|---|---|
| **HIMDS** (Hybrid Instance Metadata Service) | Gives the server an identity in Azure: a system-assigned **managed identity** in Entra ID. The server can then reach Key Vault, Storage and other services without stored passwords. |
| **Machine Configuration agent** (formerly Guest Configuration) | Evaluates and enforces **Azure Policy inside the OS**, for example a password policy or no root SSH. |
| **Extension Manager** | Installs and manages **VM extensions** from Azure, such as Azure Monitor Agent, Defender, the SQL Server extension and Custom Script. |

## Connectivity

- **Outbound HTTPS (443) only.** No inbound ports are opened on the server.
- Supports an HTTP proxy, Azure Arc gateway and Private Link for restricted networks.

## Azure prerequisites

Resource providers registered on the subscription:

- `Microsoft.HybridCompute`
- `Microsoft.GuestConfiguration`
- `Microsoft.HybridConnectivity`
- `Microsoft.AzureArcData` (for Arc-enabled SQL Server)

Least-privilege onboarding role: **Azure Connected Machine Onboarding**.

## Arc-enabled SQL Server

When a Windows machine running SQL Server is onboarded, the **Azure extension for SQL Server** is installed automatically. It discovers each instance and creates a **SQL Server - Azure Arc** resource. That resource enables:

- Inventory of instances and databases
- Best Practices Assessment
- Microsoft Defender for SQL
- License management (pay-as-you-go or license only)
- Extended Security Updates (ESU) for older versions
- Migration assessment to Azure SQL
- Microsoft Entra ID authentication

## Onboarding methods

| | One at a time | At scale |
|---|---|---|
| Method | Script generated in the portal, run on each server | Same script, authenticated with a **service principal** |
| Authentication | Interactive (device code) | Non-interactive (app ID + secret) |
| Typical use | Lab, a single server | Tens to thousands of servers via GPO, Ansible, Configuration Manager |

## Technical value

- **Single pane of glass:** every server, wherever it runs, uses the same RBAC, tags and Resource Graph queries.
- **Governance:** Azure Policy compliance reporting inside the guest OS.
- **Patching:** Azure Update Manager, with no WSUS needed.
- **Security:** Defender for Servers and Defender for SQL, with alerts flowing to Microsoft Sentinel.
- **Monitoring:** Azure Monitor Agent sends logs to Log Analytics.
- **Remote access:** SSH and RDP through Arc without opening ports, plus Run Command.
- **Fewer secrets:** managed identity replaces credentials embedded in scripts.

## Business value

- **The Arc control plane is free.** Inventory, tags, RBAC and policy assignment cost nothing. You pay only for the add-on services you enable.
- **ESU billed monthly through Arc** instead of an upfront yearly contract.
- **SQL Server pay-as-you-go** licensing billed on the Azure invoice.
- **Hybrid strategy:** keep workloads on-premises (data residency, latency, existing hardware) while using cloud management tools.
- **Migration readiness:** built-in assessment for a future move to Azure.
- **Centralized compliance and audit** reduces operations effort.
