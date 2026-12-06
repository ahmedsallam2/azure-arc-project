# 02 — Creating the VMs

## Sizing (8 GB host)

| Hyper-V name | Hostname | Generation | vCPU | RAM (startup / min / max, dynamic) | Disk | ISO |
|---|---|---|---|---|---|---|
| `Linux Server` | `arc-linux-server` | 2 | 2 | 1024 / 512 / 2048 MB | 25 GB | Ubuntu 24.04.5 |
| `Windows Server` | `arc-win-server` | 2 | 2 | 1536 / 1024 / 2560 MB | 40 GB | Windows Server 2022 (Core) |
| TBD | `arc-sql-server` | 2 | 2 | TBD | 50 GB | Windows Server 2022 (Core) |

- **Generation 2:** UEFI firmware and Secure Boot.
- **Dynamic Memory:** the VM returns unused RAM to the host. This is essential on 8 GB.
- **Dynamically expanding VHDX:** disk files grow only as data is written.
- **Hostname matters, VM name does not.** The Arc resource name in Azure comes from the guest hostname.

---

## Linux Server (hostname `arc-linux-server`): Ubuntu Server

> The Hyper-V VM name (`Linux Server`) is only a label in Hyper-V Manager. Azure Arc uses the **guest hostname** (`arc-linux-server`) as the resource name.

### 1. New Virtual Machine wizard (Hyper-V Manager → New → Virtual Machine)

| Page | Value |
|---|---|
| Name and Location | `Linux Server`, stored in `D:\HyperV\VMs` |
| Generation | Generation 2 |
| Memory | 1024 MB, Use Dynamic Memory |
| Networking | Default Switch |
| Virtual Hard Disk | Create new, 25 GB, dynamically expanding VHDX |
| Installation Options | Bootable image file → `D:\ISOs\ubuntu-24.04.5-live-server-amd64.iso` |

**Name and location:** the VM is stored on `D:` because `C:` has little free space.

![Specify Name and Location](screenshots/02-lnx-01-name-location.png)

**Generation 2:** UEFI and Secure Boot. This cannot be changed after the VM is created.

![Specify Generation](screenshots/02-lnx-02-generation.png)

**Memory:** 1024 MB startup with Dynamic Memory enabled.

![Assign Memory](screenshots/02-lnx-03-memory.png)

**Networking:** the Default Switch provides NAT and outbound internet access for the Arc agent.

![Configure Networking](screenshots/02-lnx-04-networking.png)

**Installation media:** the verified Ubuntu ISO.

![Installation Options](screenshots/02-lnx-05-installation-options.png)

**Summary:**

![Summary](screenshots/02-lnx-06-summary.png)

### 2. Settings before first boot

| Setting | Value | Why |
|---|---|---|
| Security → Secure Boot template | **Microsoft UEFI Certificate Authority** | The default template trusts only Windows boot loaders. Linux will not boot without this change. |
| Processor | 2 | |
| Memory | Min 512 MB, Max 2048 MB | Caps how much host RAM the VM can take |

The Secure Boot template is changed from *Microsoft Windows* to *Microsoft UEFI Certificate Authority*, and the processor count from the default 4 to 2. Ubuntu boots through `shim`, a boot loader signed by the Microsoft UEFI CA, so Secure Boot stays enabled.

![Security settings](screenshots/02-lnx-07-security-settings.png)

### 3. Ubuntu installer

| Screen | Choice |
|---|---|
| Install type | Ubuntu Server (not minimized) |
| Network | DHCP on `eth0` (gets `172.21.x.x` from the Default Switch) |
| Storage | Use an entire disk + LVM |
| Profile | Server name **`arc-linux-server`**, user `sallam` (gets sudo rights) |
| Ubuntu Pro | Skip |
| SSH | **Install OpenSSH server**, so the VM can be managed from the host |

The server name is the hostname that becomes the Arc resource name. Set it correctly before onboarding, because renaming the host later does not rename the Arc resource.

![Profile configuration](screenshots/02-lnx-08-profile.png)

### 4. Verification

After the install finishes, eject the ISO (**Media → DVD Drive → Eject**) and press Enter to reboot. The `[FAILED] Failed unmounting cdrom.mount` message at this point is harmless.

```bash
hostname
ip -br a s
```

Result: hostname `arc-linux-server`, and `eth0` is UP with `172.27.28.209/20`, a DHCP lease from the Default Switch (host side `172.27.16.1/20`).

![Verification](screenshots/02-lnx-09-verify.png)

From the host, SSH (TCP 22) is reachable and login works:

```powershell
Test-NetConnection 172.27.28.209 -Port 22   # TcpTestSucceeded : True
ssh sallam@172.27.28.209                    # accept the host key on first connect
```

From here on, the Linux VM is managed over SSH from the host, which makes copy and paste work.

![SSH from host](screenshots/02-lnx-10-ssh-from-host.png)

> The Default Switch picks a new subnet after a host reboot (it was `172.21.80.1/20` before), so the VM IP can change. Arc is not affected because it identifies the machine by its hostname and resource ID.

---

## Windows Server (hostname `arc-win-server`): Windows Server 2022 Core

### 1. New Virtual Machine wizard

| Page | Value |
|---|---|
| Name and Location | `Windows Server`, stored in `D:\HyperV\VMs` |
| Generation | Generation 2 |
| Memory | 2048 MB in the wizard, later lowered to 1536 MB startup (see below) |
| Networking | Default Switch |
| Virtual Hard Disk | Create new, 40 GB, dynamically expanding VHDX |
| Installation Options | Bootable image file → `D:\ISOs\SERVER_EVAL_x64FRE_en-us.iso` |

![Specify Name and Location](screenshots/02-win-01-name-location.png)

![Specify Generation](screenshots/02-win-02-generation.png)

![Assign Memory](screenshots/02-win-03-memory.png)

![Connect Virtual Hard Disk](screenshots/02-win-04-disk.png)

![Installation Options](screenshots/02-win-05-installation-options.png)

![Summary](screenshots/02-win-06-summary.png)

### 2. Settings before first boot

| Setting | Value | Why |
|---|---|---|
| Security → Secure Boot template | **Microsoft Windows** (default) | Correct for a Windows guest |
| Processor | 2 | The default is 4. Keeps the 8-thread host usable with three VMs |
| Memory | Startup 1536, Min 1024, Max 2560 MB | 2048 MB startup failed to power on with about 1.5 GB free on the host (see [troubleshooting #4](06-troubleshooting.md)) |
| Checkpoints | *Use automatic checkpoints* unchecked | Avoids a checkpoint on every start and the Revert/Continue prompt |

![Security settings](screenshots/02-win-07-security-settings.png)

### 3. Windows Setup

- Press a key at **"Press any key to boot from CD or DVD..."**. The prompt lasts only a few seconds. Without a key press, the Gen 2 VM falls through to a network boot.
- Edition: **Windows Server 2022 Standard Evaluation** (Server Core, *not* Desktop Experience), which saves about 1 GB of RAM.
- Installation type: **Custom**, on the unallocated 40 GB disk.
- First sign-in: set a strong Administrator password. Windows Server enforces complexity rules.

### 4. SConfig: rename the host

Server Core opens **SConfig** at sign-in. The initial computer name was random (`WIN-E83AH21KJFP`).

- Option `2` → `arc-win-server` → restart.
- The machine stays in **WORKGROUP**. Azure Arc does not need Active Directory.
- *Update setting: Download only* means patching will be driven later from Azure Update Manager through Arc.

### 5. Verification

```powershell
hostname
Get-NetIPAddress -AddressFamily IPv4 | Select InterfaceAlias,IPAddress
Get-Date
```

Result: hostname `arc-win-server`, and `Ethernet` has `172.27.22.104` from the Default Switch.

![Verification](screenshots/02-win-08-verify.png)

> `Get-Date` shows 12:26 PM while the host shows 10:26 PM. The clock is **correct**, but the time zone defaults to Pacific Time (UTC-8). Arc authentication relies on accurate UTC time, so this does not break onboarding. The time zone was then set to the local zone for readable logs: `Set-TimeZone -Id "Egypt Standard Time"`, after which `Get-Date` returned 10:31 PM, matching the host.

## SQL Server (hostname `arc-sql-server`): Windows Server 2022 Core + SQL Server 2022 Developer

The SQL Server VM uses the **same Windows Server 2022 ISO**. SQL Server is an application installed on top of the OS afterwards.

### 1. New Virtual Machine wizard

| Page | Value |
|---|---|
| Name and Location | `SQL Server`, stored in `D:\HyperV\VMs` |
| Generation | Generation 2 |
| Memory | 2048 MB in the wizard, lowered to 1536 MB startup in Settings |
| Networking | Default Switch |
| Virtual Hard Disk | Create new, **50 GB** (extra room for SQL data and logs) |
| Installation Options | Bootable image file → `D:\ISOs\SERVER_EVAL_x64FRE_en-us.iso` |

![Specify Name and Location](screenshots/02-sql-01-name-location.png)

![Specify Generation](screenshots/02-sql-02-generation.png)

![Assign Memory](screenshots/02-sql-03-memory.png)

![Configure Networking](screenshots/02-sql-04-networking.png)

![Connect Virtual Hard Disk](screenshots/02-sql-05-disk.png)

![Installation Options](screenshots/02-sql-06-installation-options.png)

![Summary](screenshots/02-sql-07-summary.png)

### 2. Settings before first boot

Same as the Windows Server VM: Secure Boot template **Microsoft Windows**, 2 processors, memory startup 1536 / min 1024 / max 2560 MB, automatic checkpoints off.

![Security settings](screenshots/02-sql-08-security-settings.png)

### 3. Windows Setup and SConfig

Same steps as the Windows Server VM (Server Core edition, Custom install). In SConfig, option `2` → hostname **`arc-sql-server`**, then set the time zone. (This VM was reinstalled once after a forgotten password; see [troubleshooting #6 and #7](06-troubleshooting.md).)

```powershell
Set-TimeZone -Id "Egypt Standard Time"; hostname; Get-Date
# arc-sql-server
# Saturday, December 5, 2026 11:19:57 PM
```

![Hostname and time zone](screenshots/02-sql-09-hostname-timezone.png)

### 4. SQL Server 2022 Developer installation

Server Core has no GUI, so SQL Server is installed **unattended** from the command line. This is the same method used to deploy SQL Server to many servers with a script.

1. In the VM window: **Media → DVD Drive → Insert Disk** → `D:\ISOs\SQL2022\SQLServer2022-x64-ENU-Dev.iso`.
2. Inside the VM, find the DVD drive letter:

   ```powershell
   Get-Volume | Where DriveType -eq CD-ROM    # D:  SQLServer2022
   ```

3. Run setup (also saved as [`scripts/install-sql2022.ps1`](../scripts/install-sql2022.ps1)):

   ```powershell
   D:\setup.exe /Q /INDICATEPROGRESS /ACTION=Install /FEATURES=SQLEngine /INSTANCENAME=MSSQLSERVER /SQLSVCACCOUNT="NT Service\MSSQLSERVER" /SQLSYSADMINACCOUNTS="BUILTIN\Administrators" /SQLMAXMEMORY=1024 /UPDATEENABLED=False /IACCEPTSQLSERVERLICENSETERMS
   ```

| Parameter | Meaning |
|---|---|
| `/Q /INDICATEPROGRESS` | Quiet install with no UI, with progress printed to the console |
| `/FEATURES=SQLEngine` | Database Engine only |
| `/INSTANCENAME=MSSQLSERVER` | Default instance, reached by the server name alone |
| `/SQLSVCACCOUNT="NT Service\MSSQLSERVER"` | Least-privilege virtual service account (best practice) |
| `/SQLSYSADMINACCOUNTS="BUILTIN\Administrators"` | Local administrators get the `sysadmin` role |
| `/SQLMAXMEMORY=1024` | Caps SQL Server at 1 GB, since by default it takes all available RAM |
| `/UPDATEENABLED=False` | No updates during setup. Patching is done later through Azure Update Manager |
| `/IACCEPTSQLSERVERLICENSETERMS` | Required for unattended setup |

> The `AZUREEXTENSION` setup feature was intentionally **not** used. After the machine is Arc-onboarded, Arc discovers SQL Server and installs the Azure extension for SQL Server automatically, and that behaviour is what this lab demonstrates.

4. Verification:

   ```powershell
   Get-Service MSSQLSERVER, SQLSERVERAGENT | Format-Table Name, Status, StartType
   ```

   `MSSQLSERVER` is **Running** (Automatic). `SQLSERVERAGENT` (the job scheduler) is Stopped/Manual, which is the default.

   ![SQL Server service running](screenshots/02-sql-10-sql-service-running.png)

5. Eject the ISO: **Media → DVD Drive → Eject**.

---

## Pre-onboarding checkpoints

Before any Arc work, each VM was shut down cleanly and a checkpoint was taken. The plan onboards the servers **twice** (one at a time, then all at once), and applying these checkpoints returns every VM to a clean, never-onboarded state in seconds.

Why with the VM **off**: the checkpoint captures only the disk. No RAM state is saved, and no files are open mid-write.

```powershell
# elevated PowerShell on the host
Get-VM | Get-VMCheckpoint | Format-Table VMName, Name, CheckpointType, CreationTime
```

```
VMName         Name                   CheckpointType CreationTime
------         ----                   -------------- ------------
Linux Server   Linux Server pre-onboarding         Standard 12/6/2026 1:17:00 AM
SQL Server     SQL Server pre-onboarding           Standard 12/6/2026 1:18:32 AM
Windows Server Windows Server pre-onboarding       Standard 12/6/2026 1:21:56 AM
```

![SQL Server checkpoint](screenshots/02-ckpt-01-sql-server.png)

![Windows Server checkpoint](screenshots/02-ckpt-02-windows-server.png)

![Linux Server checkpoint](screenshots/02-ckpt-03-linux-server.png)

> A checkpoint is **not a backup**: it depends on the parent `.vhdx`. Applying it later does **not** remove the Arc resource from Azure, so delete the resource in Azure first, then apply the `pre-onboarding` checkpoint.
