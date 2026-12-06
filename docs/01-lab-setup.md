# 01 — Lab Setup: Hyper-V on Windows 11 Home and ISOs

## Host

| Item | Value |
|---|---|
| OS | Windows 11 Home |
| CPU | Intel i5-1135G7, 4 cores / 8 threads, VT-x enabled in firmware |
| RAM | 8 GB |
| Storage | `C:` about 8 GB free, so all VMs and ISOs go on `D:` |

## Enabling Hyper-V on Windows 11 Home

Hyper-V is not offered on Home editions, but its packages ship in the OS (`C:\Windows\servicing\Packages\*Hyper-V*.mum`, 26 packages on this host). [`scripts/enable-hyperv.ps1`](../scripts/enable-hyperv.ps1) does two things:

1. Registers each package with `dism /online /add-package`.
2. Enables the `Microsoft-Hyper-V-All` feature (hypervisor, services, Hyper-V Manager, PowerShell module) with `/LimitAccess` so it uses local files only.

Run it from an **elevated** PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force; & ".\scripts\enable-hyperv.ps1"
```

`-Scope Process` relaxes the script policy for that window only.

> **Unsupported** on Home edition. To revert: `dism /online /disable-feature /featurename:Microsoft-Hyper-V-All`, then restart.

### Issue: hypervisor not running after the first restart

The Hyper-V services (`vmms`, `vmcompute`) and the Default Switch were present, but `HypervisorPresent` was `False`. The boot configuration was not launching the hypervisor. The fix, from an elevated prompt:

```powershell
bcdedit /set hypervisorlaunchtype auto
```

Then **Restart** (not Shut down, because Fast Startup skips a full boot).

Verification:

```powershell
(Get-CimInstance Win32_ComputerSystem).HypervisorPresent   # True
systeminfo | findstr /C:"Hyper-V Requirements"             # "A hypervisor has been detected"
```

## Networking

The built-in **Default Switch** (internal switch with NAT, host side `172.21.80.1/20`) is used. It gives every VM DHCP and outbound internet through the host, which is all the Arc agent needs (outbound 443). Arc identifies machines by hostname, so the IP changing after a reboot is not a problem.

## ISOs

All files are stored in `D:\ISOs` (git-ignored).

| File | Source | Size | Verification |
|---|---|---|---|
| `ubuntu-24.04.5-live-server-amd64.iso` | releases.ubuntu.com | 3.8 GB | SHA256 matches the official `SHA256SUMS` (`97f3d7ff…cafae0fd8`) |
| `SERVER_EVAL_x64FRE_en-us.iso` (Windows Server 2022 Evaluation, 180 days) | microsoft.com Evaluation Center | 4.7 GB | Mounted read-only. `setup.exe` is Authenticode-signed by Microsoft (valid), build `10.0.20348` |
| `SQL2022-SSEI-Dev.exe` (SQL Server 2022 Developer bootstrapper) | download.microsoft.com | 4.1 MB | Authenticode-signed by Microsoft Corporation (valid), but **retired**: it refuses to run ("This version of the installer is no longer supported") |
| `SQLServer2022-x64-ENU-Dev.iso` (SQL Server 2022 Developer full media) | download.microsoft.com (direct ISO link) | 1.1 GB | Mounted read-only. `setup.exe` is Authenticode-signed by Microsoft Corporation (valid), version `16.0.1000.6` |

### Why these versions

- **Ubuntu 24.04 LTS** instead of CentOS Stream 10: CentOS Stream 10 is not on the Arc supported-OS list. Ubuntu is the best-documented Arc distro and runs in about 1 GB of RAM.
- **Windows Server 2022** instead of 2025: the ISO is about 1 GB smaller and Arc onboarding is identical. **Server Core** is selected at install time to save about 1 GB of RAM per VM.
- **SQL Server 2022 Developer:** free, and Arc treats Developer edition as a free license type, so there are no license charges.
