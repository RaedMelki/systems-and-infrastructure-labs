<#
.SYNOPSIS
    Configures a daily Windows Server Backup (bare metal + system state) to a dedicated disk.
.DESCRIPTION
    STATUS: Reconstructed. The lab report shows a WSB schedule once a day at 12:00 to a
    dedicated disk and successful backups (15.46 GB). It was configured in the WSB
    console; this script does the same with the WindowsServerBackup cmdlets.
    WARNING: a dedicated target disk is formatted by WSB.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)][int]$TargetDiskNumber,
    [ValidatePattern('^([01]\d|2[0-3]):[0-5]\d$')][string]$At = '12:00'
)
$ErrorActionPreference = 'Stop'

$disk = Get-WBDisk | Where-Object { $_.DiskNumber -eq $TargetDiskNumber }
if (-not $disk) { throw "Disk $TargetDiskNumber not found by Get-WBDisk." }

$policy = New-WBPolicy
Add-WBBareMetalRecovery -Policy $policy
Add-WBSystemState -Policy $policy
$target = New-WBBackupTarget -Disk $disk
Add-WBBackupTarget -Policy $policy -Target $target
Set-WBSchedule -Policy $policy -Schedule ([datetime]::ParseExact($At, 'HH:mm', $null))

if ($PSCmdlet.ShouldProcess("disk $TargetDiskNumber", "Apply daily WSB policy at $At")) {
    Set-WBPolicy -Policy $policy -Force
}
