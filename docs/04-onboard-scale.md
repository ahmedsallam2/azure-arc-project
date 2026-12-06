# 04 — Onboarding at Scale (Service Principal)

Device-code sign-in needs a person at every server. At scale (tens to thousands of machines via GPO, Ansible, Configuration Manager or a script), onboarding must be **non-interactive**. A **service principal** (an application identity in Entra ID) authenticates instead of a user.

## 1. Create the service principal

**Azure Arc → Service principals → + Create**

| Field | Value | Why |
|---|---|---|
| Name | `sallam-sp-arc-onboarding` | |
| Scope | Resource group `sallam-rg-arc` | Least privilege: it can only onboard into this RG |
| Client secret expiry | **1 day** | A short-lived secret limits damage if it leaks |
| Role | **Azure Connected Machine Onboarding** | Can create and read Arc machines only: it cannot delete them, touch other resources, or read data |

The first attempt failed: *"You need the Owner or User Access Administrator role in the scope you're onboarding to."* Creating a service principal includes a **role assignment**, and assigning roles requires `Microsoft.Authorization/roleAssignments/write`, which Contributor does not have. The required role was granted on the RG, then creation succeeded.

![Permission error](screenshots/04-sp-01-permission-error.png)

![Permission error with role](screenshots/04-sp-02-permission-error-role.png)

![Details](screenshots/04-sp-03-details.png)

![Secret and role](screenshots/04-sp-04-secret-and-role.png)

The secret is shown **once**. It was downloaded as `servicePrincipal.txt` and kept **outside the repository**.

![Download secret](screenshots/04-sp-05-download-secret.png)

![Service principal created](screenshots/04-sp-06-created.png)

## 2. Reset the lab to a clean state (offboarding)

The phase 03 resources were deleted in the portal (SQL Server instance first, then the machines). Applying the `pre-onboarding` checkpoints would also have rolled back later OS updates, so the agents were removed **in place** instead. This is the same procedure used on real servers, where checkpoints do not exist.

> Order matters: **extensions → disconnect → uninstall**. Removing the agent first leaves extensions installed and unmanaged.
> `--force-local-only` is used because the Azure resources were already deleted. It clears local state only.

**Linux (`arc-linux-server`):**

```bash
sudo azcmagent disconnect --force-local-only
sudo apt purge -y azcmagent
systemctl status himdsd      # Unit himdsd.service could not be found
```

![Linux offboarding](screenshots/04-clean-01-linux-offboard.png)

**Windows (`arc-sql-server`):** the agent binary was already gone, but the SQL extension had left its own MSI and service behind.

```powershell
Get-Package *SQL*Extension*        # "Microsoft SQL Server Extension" = Arc leftover
Uninstall-Package -Name "Microsoft SQL Server Extension" -Force
Remove-Item "C:\Packages\Plugins\Microsoft.AzureData.WindowsAgent.SqlServer" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item "C:\ProgramData\AzureConnectedMachineAgent" -Recurse -Force -ErrorAction SilentlyContinue
```

`SQL Server 2022 Shared Management Objects Extensions` is part of SQL Server itself and was **kept**.

`arc-win-server` was left out of this phase because of host RAM limits and a lost local password. Its Windows script is identical to the one used for `arc-sql-server`.

## 3. Generate the at-scale scripts

**Azure Arc → Machines → Onboard/Create → Onboard existing machines → Download and run script**

The current portal has no "multiple servers" button. The **Download and run script** page itself becomes the at-scale path: *"Download the script and add service principal credentials"*. There is no server list, because Azure does not know the servers before they connect. Each server introduces itself, using its hostname. **One script is distributed to every server.**

| Deployment method | Typical use |
|---|---|
| **Basic script** (used here) | Run by hand or by any orchestration tool |
| Configuration Manager | Fleets managed by SCCM |
| Group Policy | Every domain-joined server in Active Directory |
| Ansible | Linux fleets via a playbook |

Differences from the phase 03 scripts:

| | Phase 03 | Phase 04 |
|---|---|---|
| `authType` | `token` (device code) | `principal` |
| `azcmagent connect` | `--tenant-id …` | `--service-principal-id … --service-principal-secret …` |
| Tags | included | **omitted by the portal**, so they are re-added by the orchestrator |

Files: `OnboardingScript-scale.ps1` and `OnboardingScript-scale.sh` (git-ignored, secret placeholder `<ENTER SECRET HERE>` left empty).

## 4. Onboard all servers at once

[`scripts/onboard-at-scale.ps1`](../scripts/onboard-at-scale.ps1) runs on the host (elevated) and onboards every server **in parallel**:

1. Reads the SP secret **at run time** from a file outside the repo, and never prints it.
2. Writes filled-in copies (secret + `--tags`) to a temp folder.
3. **Windows VMs:** `Copy-Item -ToSession` + `Invoke-Command -AsJob` over **PowerShell Direct**. No network and no interactive sign-in.
4. **Linux:** `scp` + `ssh -t … sudo bash` in a separate window.
5. Prints `azcmagent show` for each server, then **deletes every copy containing the secret** on the host and in the guests.

```powershell
.\scripts\onboard-at-scale.ps1 -LinuxIP 172.30.217.2
```

**arc-sql-server**: installed and connected with the service principal. No device code, `MSSQL Server Detected: true`, tags applied.

![SQL at-scale onboarding](screenshots/04-scale-01-sql-onboarding.png)

![SQL azcmagent show](screenshots/04-scale-02-sql-azcmagent-show.png)

**arc-linux-server**: connected with the same SP. Both machines share the **same correlation ID** (`91301b50-…`), which shows they were onboarded by one script.

Issues fixed in the orchestrator along the way:

- The first Linux run printed `No such file or directory`: the `scp` step had failed. The script now calls Windows' own OpenSSH (`C:\Windows\System32\OpenSSH\scp.exe`) explicitly.
- `ssh: Could not resolve hostname 172.30.217.2sudo bash …`: a missing space glued the remote command onto the host name. This was fixed in the script, and the run was completed manually over SSH.

## 5. After onboarding

- **Delete the client secret** (Service principals → Client secrets) and the local `servicePrincipal.txt`. The SP is only needed while onboarding.
- SQL extension auto-deployment is being re-tested without manual action (see [troubleshooting #14](06-troubleshooting.md)).
