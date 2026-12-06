# Unattended install of SQL Server 2022 Developer (Database Engine only) on Windows Server Core.
# Run inside arc-sql-server from an elevated PowerShell, with SQLServer2022-x64-ENU-Dev.iso attached as a DVD.

$dvd = (Get-Volume | Where-Object { $_.DriveType -eq 'CD-ROM' -and (Test-Path "$($_.DriveLetter):\setup.exe") }).DriveLetter
if (-not $dvd) { throw 'SQL Server ISO not found. Attach it from Hyper-V: Media > DVD Drive > Insert Disk.' }

& "${dvd}:\setup.exe" /Q /INDICATEPROGRESS `
    /ACTION=Install `
    /FEATURES=SQLEngine `
    /INSTANCENAME=MSSQLSERVER `
    /SQLSVCACCOUNT="NT Service\MSSQLSERVER" `
    /SQLSYSADMINACCOUNTS="BUILTIN\Administrators" `
    /SQLMAXMEMORY=1024 `
    /UPDATEENABLED=False `
    /IACCEPTSQLSERVERLICENSETERMS

Get-Service MSSQLSERVER, SQLSERVERAGENT -ErrorAction SilentlyContinue | Format-Table Name, Status, StartType
