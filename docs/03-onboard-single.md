# 03 — Onboarding: One Server at a Time

## Part A: Azure preparation

### Resource Group

| Field | Value |
|---|---|
| Subscription | Company sponsorship subscription |
| Resource group | `sallam-rg-arc` |
| Region | **West Europe** |
| Tags | `Project = arc-lab` |

- The **region** is where the Arc resources' **metadata** is stored (name, status, tags). The servers themselves stay on the laptop. West Europe is close to Egypt and supports every Arc-enabled servers and Arc SQL feature.
- **Tags** are used for ownership, cost reporting and policy. Resource Group tags are **not** inherited by the resources inside it automatically.

![Create resource group](screenshots/03-azure-01-resource-group.png)

### Resource providers

A provider must be registered on the subscription before its resource types can be created. Otherwise onboarding fails with *"The subscription is not registered to use namespace…"*.

Path: **Subscriptions → (subscription) → Settings → Resource providers → Register**

| Provider | Used for | Status |
|---|---|---|
| `Microsoft.HybridCompute` | Arc-enabled servers (`Microsoft.HybridCompute/machines`) | Registered |
| `Microsoft.GuestConfiguration` | Azure Policy machine configuration inside the OS | Registered |
| `Microsoft.HybridConnectivity` | SSH/RDP through Arc without inbound ports | Registered |
| `Microsoft.AzureArcData` | SQL Server enabled by Azure Arc | Registered |

![Microsoft.HybridCompute](screenshots/03-azure-02-rp-hybridcompute.png)

![Microsoft.GuestConfiguration](screenshots/03-azure-03-rp-guestconfiguration.png)

![Microsoft.HybridConnectivity](screenshots/03-azure-04-rp-hybridconnectivity.png)

![Microsoft.AzureArcData](screenshots/03-azure-05-rp-azurearcdata.png)

CLI equivalent (Cloud Shell):

```bash
for ns in Microsoft.HybridCompute Microsoft.GuestConfiguration Microsoft.HybridConnectivity Microsoft.AzureArcData; do
  az provider register --namespace $ns
done
```

## Part B: Linux (`arc-linux-server`)

### 1. Generate the script in the portal

**Azure Arc → Machines → + Add/Create → Add a machine → Add a single server → Generate script**

| Page | Value |
|---|---|
| Basics | Subscription, RG `sallam-rg-arc`, Region West Europe (changed to North Europe later, see below), OS **Linux** |
| Connectivity method | **Public endpoint** (agent talks to Azure directly over outbound 443; no proxy, no Arc gateway) |
| Tags | `City=Cairo`, `CountryOrRegion=Egypt`, custom `Project=arc-lab` |
| Download and run script | `OnboardingScript.sh` (git-ignored, because it contains subscription and tenant IDs) |

No paid add-ons (Defender, Update Manager, Automanage) were enabled.

![Basics](screenshots/03-lnx-01-basics.png)

![Connectivity method](screenshots/03-lnx-02-connectivity.png)

![Tags](screenshots/03-lnx-03-tags.png)

### 2. What the script does

| Lines | Action |
|---|---|
| Variables | `subscriptionId`, `resourceGroup`, `tenantId`, `location`, `correlationId`, and **`authType="token"`**, meaning interactive device-code sign-in (the difference from the at-scale method in phase 04) |
| Download | `wget https://gbl.his.arc.azure.com/azcmagent-linux` → `/tmp/install_linux_azcmagent.sh`. On failure, a log is posted to the Arc service for support |
| Install | Adds the `packages.microsoft.com` repository and installs the `azcmagent` package and its services: `himdsd` (identity), `gcad` (machine configuration), `extd` (extensions) |
| Connect | `azcmagent connect …` creates the `Microsoft.HybridCompute/machines` resource, requests a **system-assigned managed identity**, and stores its key locally. `--enable-automatic-upgrade` keeps the agent updated |

> **Fix applied before running:** the portal emitted `--tags '…,Project'` with no value, because the tag value was not committed before Download. It was corrected to `Project=arc-lab`.

### 3. Run it

```powershell
# from the host
scp "OnboardingScript.sh" sallam@<IP>:~
ssh sallam@<IP>
```

```bash
sudo bash OnboardingScript.sh
```

The agent prints a device code. Open `https://login.microsoft.com/device` on any machine, enter the code and sign in with the company account. The user's token is used **once**, to create the resource. After that the server authenticates with its own managed identity.

![Copy and connect over SSH](screenshots/03-lnx-04-scp-ssh.png)

Device-code flow in the browser:

![Enter code](screenshots/03-lnx-05-device-code.png)

![Pick account](screenshots/03-lnx-06-pick-account.png)

Entra ID shows an extra **"Approve sign-in on another device"** page. It is a protection against device-code phishing. Approve only when you started the sign-in yourself, as here from the SSH session.

![Approve sign-in](screenshots/03-lnx-07-approve-signin.png)

![Signed in](screenshots/03-lnx-08-signed-in.png)

### 4. Issues hit (see [troubleshooting](06-troubleshooting.md))

1. **#9:** the first device code expired before sign-in (`context deadline exceeded`). Re-running the script fixed it.
2. **#11:** after sign-in, Azure rejected **West Europe** for this subscription with `The selected region is currently not accepting new customers`. The location was switched to **North Europe** and the script re-run:

   ```bash
   sed -i 's/westeurope/northeurope/' OnboardingScript.sh
   sudo bash OnboardingScript.sh
   ```

   The Resource Group stays in West Europe. A resource's region does not have to match its Resource Group's region.

Result: `Connected machine to Azure`. The progress shows *Creating resource in Azure → Retrieving certificate → Connected*.

![Connected](screenshots/03-lnx-09-connected.png)

### 5. Verification

**On the server:**

```bash
sudo azcmagent show
```

| Field | Value |
|---|---|
| Agent Status | **Connected** |
| Location | `northeurope` |
| Resource Name / Group | `arc-linux-server` / `sallam-rg-arc` |
| Identity Type | `SystemAssigned` (managed identity) |
| Identity Key Store | `Filesystem` (no TPM in the VM) |
| Agent Version | `1.70.03595.1654` |
| MSSQL Server Detected | `false` (expected on this server) |
| Dependent services | `himdsd`, `arcproxyd`, `extd`, `gcad` all **active** |
| Auto Upgrade | enabled (`/etc/cron.d/azcmagent_autoupgrade`) |

The agent sends a **heartbeat** about every 5 minutes. If Azure hears nothing for about 15 minutes, the status changes to *Disconnected*. `sudo azcmagent check --location northeurope` tests every required endpoint and is the first command to run when troubleshooting.

![azcmagent show](screenshots/03-lnx-10-azcmagent-show.png)

**In the portal:** Azure Arc → Machines lists `arc-linux-server` as **Connected**, Ubuntu 24.04, Defender *Not enabled*, Monitoring *Not installed* (no paid add-ons).

![Portal machines](screenshots/03-lnx-11-portal-machines.png)

The resource type is **Machine - Azure Arc** (`Microsoft.HybridCompute/machines`), not an Azure VM. The Overview shows location North Europe, OS, agent version and the tags.

![Portal overview](screenshots/03-lnx-12-portal-overview.png)

## Part C: Windows (`arc-win-server`)

### 1. Generate the script

Same portal flow as Linux, with **Region = North Europe** from the start and **OS = Windows**. Output: `OnboardingScript.ps1` (git-ignored). The tags were complete this time (`Project=arc-lab`).

![Basics](screenshots/03-win-01-basics.png)

![Connectivity method](screenshots/03-win-02-connectivity.png)

What the Windows script does (same download → install → connect flow as Linux):

| Part | Action |
|---|---|
| `Restart-AsAdmin` | Re-launches itself elevated if not running as Administrator (the Windows counterpart of `sudo`) |
| `$env:` variables | Subscription, RG, tenant, location, `AUTH_TYPE=token` (device code), correlation ID |
| `SecurityProtocol -bor 3072` | Forces **TLS 1.2**, which Azure endpoints require |
| Download | `https://gbl.his.arc.azure.com/azcmagent-windows` → `C:\Windows\AzureConnectedMachineAgent\temp\install_windows_azcmagent.ps1` |
| Install | Downloads `AzureConnectedMachineAgent.msi`, **validates its signature**, and installs the services `himds`, `arcproxy`, `ExtensionService`, `GCArcService` |
| Connect | `azcmagent.exe connect …` with the same arguments as on Linux |
| `catch` | Posts the error to the Arc log endpoint and prints it in red |

### 2. Copy the script into the VM (no network needed)

Server Core has no SSH, so the file was copied over **Hyper-V integration services** from an elevated PowerShell on the host:

```powershell
Enable-VMIntegrationService -VMName "Windows Server" -Name "Guest Service Interface"
Copy-VMFile -Name "Windows Server" -SourcePath "D:\GBG Intern\azure arc task\OnboardingScript.ps1" `
            -DestinationPath "C:\OnboardingScript.ps1" -CreateFullPath -FileSource Host
```

`Copy-VMFile` sends the file over **VMBus**, the internal channel between the Hyper-V host and the guest, so it needs no IP connectivity or credentials. *Guest Service Interface* is off by default and must be enabled first. (PowerShell Direct, `New-PSSession -VMName … ; Copy-Item -ToSession`, is an alternative.)

![Copy-VMFile](screenshots/03-win-03-copy-vmfile.png)

### 3. Run it in the VM console

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force; & C:\OnboardingScript.ps1
```

Then the same device-code sign-in as Linux.

![Signed in](screenshots/03-win-04-signed-in.png)

Notable lines in the output:

- `Checking if this is an Azure virtual machine … The operation has timed out`: the installer probes the Azure Instance Metadata Service. Arc refuses to onboard real Azure VMs, so a timeout here is the **expected** result on-premises.
- `MSI signature validation completed successfully`: the agent package is verified before install.
- `Connected machine to Azure`.

![Install and connect](screenshots/03-win-05-install-and-connect.png)

![Connected](screenshots/03-win-06-connected.png)

### 4. Verification

```powershell
& "$env:ProgramW6432\AzureConnectedMachineAgent\azcmagent.exe" show
```

Agent Status **Connected**, Location `northeurope`, Identity `SystemAssigned`, Key store `Filesystem`, agent `1.70.03595.3521`. The services `himds`, `arcproxy`, `extensionservice` and `gcarcservice` are **running**. `SMS Agent Host (CcmExec): unknown` is just the Configuration Manager client, which is not installed (expected). `MSSQL Server Detected: false` is expected here.

![azcmagent show](screenshots/03-win-07-azcmagent-show.png)

**In the portal:** `arc-win-server` is **Connected**. `arc-linux-server` shows **Offline** because that VM had been shut down to free RAM. This is expected: the status flips after about 15 minutes without a heartbeat and returns to Connected when the VM boots.

![Portal machines](screenshots/03-win-08-portal-machines.png)

The Overview also shows **License type: Evaluation, Licensed**. Arc reads the Windows license state, which is the basis for features such as Windows Server Management enabled by Azure Arc and ESU.

![Portal overview](screenshots/03-win-09-portal-overview.png)

## Part D: SQL Server (`arc-sql-server`)

### 1. Same script, different server

`OnboardingScript.ps1` contains **no machine name**, only subscription, RG, region and tenant. The resource name comes from the hostname at run time, so the **same script** was reused unchanged. This is the idea behind at-scale onboarding (phase 04).

```powershell
# host (elevated)
Enable-VMIntegrationService -VMName "SQL Server" -Name "Guest Service Interface"
Copy-VMFile -Name "SQL Server" -SourcePath "D:\GBG Intern\azure arc task\OnboardingScript.ps1" `
            -DestinationPath "C:\OnboardingScript.ps1" -CreateFullPath -FileSource Host
# inside the VM
Set-ExecutionPolicy -Scope Process Bypass -Force; & C:\OnboardingScript.ps1
```

![Signed in](screenshots/03-sql-01-signed-in.png)

![Connected](screenshots/03-sql-02-connected.png)

### 2. SQL Server detected

`azcmagent show` now reports **`MSSQL Server Detected : true`**. This flag triggers the automatic SQL Server onboarding.

![azcmagent show](screenshots/03-sql-03-azcmagent-show.png)

![Portal machines](screenshots/03-sql-04-portal-machines.png)

![Portal overview](screenshots/03-sql-05-portal-overview.png)

### 3. SQL extension (installed manually)

When Arc detects SQL Server, Azure is expected to deploy the **`WindowsAgent.SqlServer`** extension (Azure extension for SQL Server) **automatically**. The extension discovers the `MSSQLSERVER` instance and creates a **SQL Server - Azure Arc** resource (`Microsoft.AzureArcData/sqlServerInstances`).

**In this run the automatic deployment did not happen**, so the extension was **installed manually** on the machine. See [troubleshooting #14](06-troubleshooting.md). The automatic path is re-tested during the at-scale onboarding in phase 04.

**Machine → Settings → Extensions**

![SQL extension](screenshots/03-sql-06-sql-extension.png)

> SQL Server setup's own `AZUREEXTENSION` feature was deliberately not used.

Once the extension ran, the instance appeared under **Azure Arc → Data services → SQL Server instances** as a separate resource: `arc-sql-server`, **SQL Server 2022**, Standalone instance, service type **Engine**, mode **Connected**, North Europe.

![SQL Server instance](screenshots/03-sql-08-sql-instance.png)

### 4. Bonus: Run Command through Arc

The local Administrator password of `arc-sql-server` was reset **from the Azure portal** with **Run command (preview)**, with no console or network access to the VM. The Arc agent ran the script locally as SYSTEM and reported **Succeeded**. This is the "recovery without line of sight" capability Arc gives on-premises servers.

**Machine → Settings → Run command → Run script** (`reset-admin-password`)

![Run command](screenshots/03-sql-07-run-command.png)

## Result

All three servers are onboarded **one at a time** into `sallam-rg-arc` (North Europe), each with a system-assigned managed identity. SQL Server was detected by the agent, and the SQL extension was installed manually.

State before the phase 04 cleanup: all three machines are listed and show **Offline** because the VMs were shut down. The list is filtered on `sallam` because the subscription is shared with other trainees.

![Machines before cleanup](screenshots/03-final-01-machines-before-cleanup.png)
