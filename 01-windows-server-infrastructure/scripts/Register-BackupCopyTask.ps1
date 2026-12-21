<#
.SYNOPSIS
    Registers the DailyBackup scheduled task (02:00) that runs Copy-BackupToShare.ps1.
.DESCRIPTION
    STATUS: Reconstructed. The lab registered "DailyBackup", daily at 2am, run as
    MYDOMAIN\Administrator with highest privileges (State: Ready). This version runs as
    a group Managed Service Account (gMSA) or SYSTEM instead of a domain admin, so no
    administrator password is stored in the task.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$TaskName = 'DailyBackup',
    [string]$ScriptPath = 'C:\Scripts\Copy-BackupToShare.ps1',
    [Parameter(Mandatory)][string]$Destination,
    [string]$At = '02:00',
    [string]$RunAs = 'NT AUTHORITY\SYSTEM'   # or a gMSA such as MYDOMAIN\gmsa-backup$
)
$ErrorActionPreference = 'Stop'

$arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$ScriptPath`" -Destination `"$Destination`""
$action = New-ScheduledTaskAction -Execute 'PowerShell.exe' -Argument $arguments
$trigger = New-ScheduledTaskTrigger -Daily -At $At
$logonType = if ($RunAs -like '*$') { 'Password' } else { 'ServiceAccount' }
$principal = New-ScheduledTaskPrincipal -UserId $RunAs -LogonType $logonType -RunLevel Highest

if ($PSCmdlet.ShouldProcess($TaskName, "Register daily task at $At as $RunAs")) {
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Force
}
