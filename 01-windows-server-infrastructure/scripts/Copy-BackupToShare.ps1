<#
.SYNOPSIS
    Copies the local Windows Server Backup image to the storage share and logs the result.
.DESCRIPTION
    STATUS: Reconstructed. The lab ran the copy interactively (E:\WindowsImageBackup to
    \\<storage>\StorageShare\WindowsImageBackup) and scheduled C:\Scripts\Backup.ps1,
    whose content is not in the evidence. This script is a new version of that job.
    It uses robocopy /MIR so that each run only sends changed files, and it returns a
    non-zero exit code when the copy fails, so the scheduled task shows the failure.
#>
[CmdletBinding()]
param(
    [string]$Source = 'E:\WindowsImageBackup',
    [Parameter(Mandatory)][string]$Destination,   # e.g. \\SRV-STORAGE\StorageShare\WindowsImageBackup
    [string]$LogDirectory = 'C:\Scripts\Logs'
)
$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $Source)) { Write-Error "Source not found: $Source" -ErrorAction Continue; exit 2 }
New-Item -ItemType Directory -Path $LogDirectory -Force | Out-Null
$log = Join-Path $LogDirectory ("backup-copy-{0:yyyyMMdd-HHmmss}.log" -f (Get-Date))

robocopy $Source $Destination /MIR /R:2 /W:10 /NP /LOG:$log | Out-Null
# robocopy exit codes 0-7 mean success (with or without copied files); 8 and above mean failure.
$code = $LASTEXITCODE
if ($code -ge 8) {
    Write-Error "robocopy failed with exit code $code. See $log" -ErrorAction Continue
    exit 1
}
Write-Output "Backup copy OK (robocopy code $code). Log: $log"
exit 0
