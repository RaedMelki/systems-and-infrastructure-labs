# STATUS: Transcribed (from screenshots c4 and c8 of the exam lab, part 3, 4 Dec 2025).
# These are commands typed interactively in PowerShell on the storage and backup
# servers, not a saved script. Host names were replaced with <...> placeholders.
# The content of C:\Scripts\Backup.ps1 is NOT visible in any screenshot, so it is
# not transcribed here. See ../New-StorageShare.ps1 and ../Register-BackupCopyTask.ps1
# for the reconstructed versions.

# --- On the storage server (screenshot c4) ---
$sharePath = "C:\StorageShare"
icacls $sharePath /grant "<HOST>\Administrator:(OI)(CI)M"
Grant-SmbShareAccess -Name "StorageShare" -AccountName "<HOST>\Administrator" -AccessRight Full -Force

# --- On the backup server (screenshot c8) ---
$source = "E:\WindowsImageBackup"
$destination = "\\192.168.56.13\StorageShare\WindowsImageBackup"
New-Item -Path $destination -ItemType Directory -Force
Copy-Item -Path "$source\*" -Destination $destination -Recurse -Force

$action = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument "-File C:\Scripts\Backup.ps1"
$trigger = New-ScheduledTaskTrigger -Daily -At 2am
Register-ScheduledTask -Action $action -Trigger $trigger -TaskName "DailyBackup" -User "MYDOMAIN\Administrator" -RunLevel Highest
