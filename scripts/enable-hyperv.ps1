# Enables Hyper-V on Windows 11 Home (unofficial: installs the in-box Hyper-V packages via DISM).
# Run from an elevated PowerShell (Run as Administrator). A reboot is required afterwards.

$ErrorActionPreference = 'Stop'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { throw 'Run this script from PowerShell opened as Administrator.' }

$packages = Get-ChildItem "$env:SystemRoot\servicing\Packages\*Hyper-V*.mum"
Write-Host "Installing $($packages.Count) Hyper-V packages..." -ForegroundColor Cyan

foreach ($pkg in $packages) {
    Write-Host "-> $($pkg.Name)"
    dism.exe /online /norestart /add-package:"$($pkg.FullName)" | Out-Null
}

Write-Host 'Enabling Microsoft-Hyper-V-All feature...' -ForegroundColor Cyan
dism.exe /online /enable-feature /featurename:Microsoft-Hyper-V-All /LimitAccess /ALL /norestart

Write-Host ''
Write-Host 'Done. Restart Windows to finish enabling Hyper-V.' -ForegroundColor Green
