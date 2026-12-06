<#
.SYNOPSIS
  Onboards several servers to Azure Arc AT THE SAME TIME, non-interactively, with a service principal.

.DESCRIPTION
  Runs on the Hyper-V host from an elevated PowerShell.
  - Reads the service principal secret at run time from a file OUTSIDE the repo (never stored in git).
  - Builds filled-in copies of the portal-generated scripts in a temp folder (secret + tags injected).
  - Linux  : copied with scp and run with sudo over SSH, in its own window.
  - Windows: copied and run over PowerShell Direct (VMBus, no network needed), as a background job.
  - Both run in parallel, then the temp copies are deleted from the host and the guests.

.EXAMPLE
  .\scripts\onboard-at-scale.ps1 -LinuxIP 172.27.20.132
#>
param(
    [Parameter(Mandatory)] [string] $LinuxIP,
    [string]   $LinuxUser     = 'sallam',
    [string[]] $WindowsVMs    = @('SQL Server'),
    [string]   $SpFile        = "$env:USERPROFILE\Downloads\servicePrincipal.txt",
    [string]   $RepoRoot      = (Split-Path $PSScriptRoot -Parent),
    [string]   $Tags          = 'City=Cairo,CountryOrRegion=Egypt,Project=arc-lab'
)
$ErrorActionPreference = 'Stop'

# --- 1. Secret (read at run time, never printed) -------------------------------------------
$spText = Get-Content -LiteralPath $SpFile -Raw
if ($spText -notmatch '\$ServicePrincipalClientSecret\s*=\s*"?([^"\r\n]+)"?') { throw "Secret not found in $SpFile" }
$secret = $Matches[1].Trim()
Write-Host "Service principal secret loaded from $SpFile (not shown)." -ForegroundColor Cyan

# --- 2. Filled-in temp copies ------------------------------------------------------------
$work = Join-Path $env:TEMP ("arc-scale-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $work | Out-Null

function New-FilledScript($src, $dst, [switch]$Unix) {
    $text = [IO.File]::ReadAllText($src)
    $text = $text.Replace('<ENTER SECRET HERE>', $secret)
    $text = $text.Replace('--enable-automatic-upgrade', "--tags '$Tags' --enable-automatic-upgrade")
    if ($Unix) { $text = $text -replace "`r`n", "`n" }
    [IO.File]::WriteAllText($dst, $text, (New-Object Text.UTF8Encoding($false)))
}
$linScript = Join-Path $work 'OnboardingScript-scale.sh'
$winScript = Join-Path $work 'OnboardingScript-scale.ps1'
New-FilledScript (Join-Path $RepoRoot 'OnboardingScript-scale.sh')  $linScript -Unix
New-FilledScript (Join-Path $RepoRoot 'OnboardingScript-scale.ps1') $winScript

try {
    # --- 3a. Windows VMs: PowerShell Direct, background jobs ------------------------------
    $jobs = @()
    if ($WindowsVMs) { $cred = Get-Credential -UserName 'Administrator' -Message 'Local Administrator of the Windows VMs' }
    $jobs = foreach ($vm in $WindowsVMs) {
        $s = New-PSSession -VMName $vm -Credential $cred
        Copy-Item -LiteralPath $winScript -Destination 'C:\OnboardingScript-scale.ps1' -ToSession $s
        Write-Host "[$vm] script copied over PowerShell Direct, starting onboarding..." -ForegroundColor Cyan
        Invoke-Command -Session $s -AsJob -JobName "arc-$vm" -ScriptBlock {
            Set-ExecutionPolicy -Scope Process Bypass -Force
            try { & C:\OnboardingScript-scale.ps1 } finally { Remove-Item C:\OnboardingScript-scale.ps1 -Force -ErrorAction SilentlyContinue }
            "`n----- azcmagent show -----"
            & "$env:ProgramW6432\AzureConnectedMachineAgent\azcmagent.exe" show
        }
    }

    # --- 3b. Linux: scp + ssh sudo, in its own window (sudo needs the password) ------------
    # Use Windows' built-in OpenSSH explicitly: Git-for-Windows' scp reads "C:\..." as a remote host named "C".
    $scp = "$env:windir\System32\OpenSSH\scp.exe"
    $ssh = "$env:windir\System32\OpenSSH\ssh.exe"
    $remote = "/home/$LinuxUser/OnboardingScript-scale.sh"
    $linCmd = "& '$scp' '$linScript' ${LinuxUser}@${LinuxIP}:$remote; " +
              "& '$ssh' -t ${LinuxUser}@${LinuxIP} 'sudo bash $remote; rm -f $remote; echo; echo ----- azcmagent show -----; sudo azcmagent show'; " +
              "Read-Host 'Linux done - press Enter to close'"
    Write-Host "[Linux $LinuxIP] onboarding in a new window (type the SSH/sudo password there)..." -ForegroundColor Cyan
    $linProc = Start-Process powershell -ArgumentList '-NoProfile', '-Command', $linCmd -PassThru

    # --- 4. Wait and report ---------------------------------------------------------------
    if ($jobs) { $jobs | Wait-Job | Out-Null }
    foreach ($j in $jobs) {
        Write-Host "`n===== $($j.Name) =====" -ForegroundColor Green
        Receive-Job $j
    }
    $linProc.WaitForExit()
    Write-Host "`nAll onboarding runs finished. Check Azure Arc > Machines." -ForegroundColor Green
}
finally {
    Get-PSSession | Where-Object ConfigurationName -eq 'Microsoft.PowerShell' | Remove-PSSession -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "Temp copies with the secret removed from $work" -ForegroundColor DarkGray
}
