<#
.SYNOPSIS
    Integration test of the Windows Server scripts on a real Windows Server.
.DESCRIPTION
    Runs the scripts for real (no mocks) on a disposable Windows Server, such as a
    GitHub Actions windows-latest runner, and checks the result of each one:
      - New-StorageShare.ps1      share and NTFS permissions, SMB encryption
      - New-IisHttpsSite.ps1      IIS installed, HTTPS site served, no HTTP binding
      - Backup-IisServer.ps1      configuration, site files and PFX saved to the share
      - Copy-BackupToShare.ps1    robocopy mirror, identical files, error exit codes
      - Register-BackupCopyTask   daily task as SYSTEM, started once, result 0
    AD DS, DHCP authorisation, GPO and Hyper-V need a domain or nested virtualisation
    and stay covered by the Pester unit tests only.

    DO NOT RUN ON A SERVER YOU CARE ABOUT: it installs IIS, creates a share, a local
    group, a certificate and a scheduled task. All data is synthetic.
    Run in Windows PowerShell 5.1 as Administrator (WebAdministration needs it).
#>
[CmdletBinding()]
param(
    [string]$ResultFile = (Join-Path $PSScriptRoot '..\results\windows-integration.log')
)
$ErrorActionPreference = 'Stop'
$scripts = Resolve-Path (Join-Path $PSScriptRoot '..\..\scripts')
$script:failures = 0
$log = New-Object System.Collections.Generic.List[string]

function Write-Result([string]$Name, [bool]$Ok, [string]$Detail = '') {
    $line = '{0}: {1}{2}' -f $(if ($Ok) { 'PASS' } else { 'FAIL' }), $Name, $(if ($Detail) { " ($Detail)" } else { '' })
    if (-not $Ok) { $script:failures++ }
    $log.Add($line); Write-Output $line
}
function Write-Section([string]$Title) { $log.Add("== $Title"); Write-Output "== $Title" }

$os = Get-CimInstance Win32_OperatingSystem
Write-Section ("{0}, build {1}, PowerShell {2}" -f $os.Caption, $os.BuildNumber, $PSVersionTable.PSVersion)

# --- 1. Storage share ------------------------------------------------------------------
Write-Section 'New-StorageShare.ps1'
$group = 'LabBackupWriters'
if (-not (Get-LocalGroup -Name $group -ErrorAction SilentlyContinue)) {
    New-LocalGroup -Name $group -Description 'Integration test: backup writers' | Out-Null
}
$account = "$env:COMPUTERNAME\$group"
& "$scripts\New-StorageShare.ps1" -Path 'C:\StorageShare' -ShareName 'StorageShare' -BackupGroup $account | Out-Null

$share = Get-SmbShare -Name StorageShare
Write-Result 'share exists with SMB encryption' ($share.EncryptData -eq $true)
$access = Get-SmbShareAccess -Name StorageShare
Write-Result 'Everyone removed from the share' (-not ($access | Where-Object AccountName -eq 'Everyone')) (($access | ForEach-Object { "$($_.AccountName)=$($_.AccessRight)" }) -join ', ')
Write-Result 'backup group has Change on the share' ([bool]($access | Where-Object { $_.AccountName -like "*\$group" -and $_.AccessRight -eq 'Change' }))
$acl = Get-Acl 'C:\StorageShare'
Write-Result 'NTFS inheritance from C:\ removed' $acl.AreAccessRulesProtected
Write-Result 'no access for BUILTIN\Users' (-not ($acl.Access | Where-Object IdentityReference -like '*\Users'))
Write-Result 'backup group has Modify on NTFS' ([bool]($acl.Access | Where-Object { $_.IdentityReference -like "*\$group" -and ($_.FileSystemRights -band [Security.AccessControl.FileSystemRights]::Modify) -eq [Security.AccessControl.FileSystemRights]::Modify }))

# --- 2. IIS over HTTPS -----------------------------------------------------------------
Write-Section 'New-IisHttpsSite.ps1'
$hostName = 'web.lab.test'
$sitePath = 'C:\IIS WEB'
New-Item -ItemType Directory -Path $sitePath -Force | Out-Null
Set-Content -Path (Join-Path $sitePath 'index.html') -Value '<h1>Lab site over HTTPS</h1>' -Encoding ASCII
$timer = [Diagnostics.Stopwatch]::StartNew()
& "$scripts\New-IisHttpsSite.ps1" -SiteName 'LabSite' -PhysicalPath $sitePath -HostName $hostName | Out-Null
Write-Result 'IIS installed and site created' ((Get-WindowsFeature Web-Server).Installed) ("{0:n0} s" -f $timer.Elapsed.TotalSeconds)
Import-Module WebAdministration
$bindings = @(Get-WebBinding -Name 'LabSite')
Write-Result 'only an HTTPS binding remains' (($bindings.Count -eq 1) -and ($bindings[0].protocol -eq 'https')) (($bindings | ForEach-Object { "$($_.protocol) $($_.bindingInformation)" }) -join '; ')
$cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -eq "CN=$hostName" } | Select-Object -First 1
Write-Result 'certificate for the host name' ([bool]$cert)
$body = & curl.exe -s -k --resolve "${hostName}:443:127.0.0.1" "https://$hostName/"
Write-Result 'page served over HTTPS' ("$body" -match 'Lab site over HTTPS')
# TLS handshake with SNI: which protocol is negotiated, and is the served certificate ours?
$tcp = New-Object Net.Sockets.TcpClient('127.0.0.1', 443)
$ssl = New-Object Net.Security.SslStream($tcp.GetStream(), $false, { $true })   # lab: self-signed, checked by thumbprint below
$ssl.AuthenticateAsClient($hostName)
$served = New-Object Security.Cryptography.X509Certificates.X509Certificate2($ssl.RemoteCertificate)
Write-Result 'TLS handshake serves the site certificate' (($served.Thumbprint -eq $cert.Thumbprint) -and ("$($ssl.SslProtocol)" -match 'Tls1[23]')) ("$($ssl.SslProtocol), $($ssl.CipherAlgorithm) $($ssl.CipherStrength)-bit")
$ssl.Dispose(); $tcp.Dispose()
$plain = & curl.exe -s --max-time 5 -H "Host: $hostName" 'http://127.0.0.1/'
Write-Result 'lab page not served over plain HTTP' (-not ("$plain" -match 'Lab site over HTTPS'))

# Scripts that end with "exit N" are called with & : exit ends only that script and sets $LASTEXITCODE.

# --- 3. IIS backup to the share ----------------------------------------------------------
Write-Section 'Backup-IisServer.ps1'
$pfxPassword = New-Object System.Security.SecureString
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes(($bytes = New-Object byte[] 24))
[Convert]::ToBase64String($bytes).ToCharArray() | ForEach-Object { $pfxPassword.AppendChar($_) }
$backupRoot = '\\localhost\StorageShare\IIS'
New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
& "$scripts\Backup-IisServer.ps1" -BackupRoot $backupRoot -SitePath $sitePath -CertificateThumbprint $cert.Thumbprint -PfxPassword $pfxPassword | Out-Null
Write-Result 'backup script exit code 0' ($LASTEXITCODE -eq 0) "exit $LASTEXITCODE"
$run = Get-ChildItem $backupRoot -Directory | Sort-Object Name | Select-Object -Last 1
Write-Result 'dated backup folder on the share' ([bool]$run) $run.Name
Write-Result 'applicationHost.config saved' (Test-Path (Join-Path $run.FullName 'IIS_Config\applicationHost.config'))
Write-Result 'site files saved' (Test-Path (Join-Path $run.FullName 'Site_Web\index.html'))
$pfx = Join-Path $run.FullName 'site-certificate.pfx'
$pfxOk = $false
if (Test-Path $pfx) { $pfxOk = ((Get-PfxData -FilePath $pfx -Password $pfxPassword).EndEntityCertificates[0].Thumbprint -eq $cert.Thumbprint) }
Write-Result 'PFX exported and readable with its password' $pfxOk

# --- 4. Backup copy with robocopy --------------------------------------------------------
Write-Section 'Copy-BackupToShare.ps1'
$source = 'C:\LabImageBackup'
New-Item -ItemType Directory -Path "$source\Catalog" -Force | Out-Null
1..20 | ForEach-Object { Set-Content -Path "$source\Catalog\block-$_.dat" -Value ('synthetic block ' + $_ + ' ' + ('x' * 4096)) -Encoding ASCII }
$dest = '\\localhost\StorageShare\WindowsImageBackup'
& "$scripts\Copy-BackupToShare.ps1" -Source $source -Destination $dest -LogDirectory 'C:\Scripts\Logs' | Out-Null
Write-Result 'first copy exit code 0' ($LASTEXITCODE -eq 0) "exit $LASTEXITCODE"
$srcHash = Get-ChildItem $source -Recurse -File | ForEach-Object { (Get-FileHash $_.FullName).Hash } | Sort-Object
$dstHash = Get-ChildItem $dest -Recurse -File | ForEach-Object { (Get-FileHash $_.FullName).Hash } | Sort-Object
Write-Result 'copied files identical (SHA-256)' ((Compare-Object $srcHash $dstHash).Count -eq 0 -and $srcHash.Count -eq 20) "$($dstHash.Count) files"
Remove-Item "$source\Catalog\block-1.dat"
& "$scripts\Copy-BackupToShare.ps1" -Source $source -Destination $dest -LogDirectory 'C:\Scripts\Logs' | Out-Null
Write-Result 'mirror run removes deleted files' (($LASTEXITCODE -eq 0) -and -not (Test-Path "$dest\Catalog\block-1.dat"))
& "$scripts\Copy-BackupToShare.ps1" -Source 'C:\DoesNotExist' -Destination $dest -LogDirectory 'C:\Scripts\Logs' 2>$null | Out-Null
Write-Result 'missing source returns exit code 2' ($LASTEXITCODE -eq 2) "exit $LASTEXITCODE"

# --- 5. Scheduled task -------------------------------------------------------------------
Write-Section 'Register-BackupCopyTask.ps1'
New-Item -ItemType Directory -Path 'C:\Scripts' -Force | Out-Null
Copy-Item "$scripts\Copy-BackupToShare.ps1" 'C:\Scripts\Copy-BackupToShare.ps1' -Force
$taskDest = 'C:\StorageShare\TaskCopy'   # local path: SYSTEM has no network identity on a workgroup runner
& "$scripts\Register-BackupCopyTask.ps1" -ScriptPath 'C:\Scripts\Copy-BackupToShare.ps1' -Destination $taskDest -At '02:00' | Out-Null
$task = Get-ScheduledTask -TaskName DailyBackup
$info = "state $($task.State), runs as $($task.Principal.UserId), $($task.Principal.RunLevel), at $(([datetime]$task.Triggers[0].StartBoundary).ToString('HH:mm'))"
Write-Result 'task registered as SYSTEM at 02:00' (($task.Principal.UserId -match 'SYSTEM') -and ([datetime]$task.Triggers[0].StartBoundary).ToString('HH:mm') -eq '02:00') $info
# The task's default source is E:\WindowsImageBackup; point it at the synthetic data for one run.
$task.Actions[0].Arguments = $task.Actions[0].Arguments + " -Source `"$source`""
Set-ScheduledTask -TaskName DailyBackup -Action $task.Actions[0] | Out-Null
Start-ScheduledTask -TaskName DailyBackup
$deadline = (Get-Date).AddSeconds(90)
do { Start-Sleep 3; $ti = Get-ScheduledTaskInfo -TaskName DailyBackup } while ((Get-ScheduledTask -TaskName DailyBackup).State -eq 'Running' -and (Get-Date) -lt $deadline)
Write-Result 'task run finished with result 0' ($ti.LastTaskResult -eq 0) ("LastTaskResult {0}" -f $ti.LastTaskResult)
Write-Result 'task copied the files' ((Get-ChildItem $taskDest -Recurse -File -ErrorAction SilentlyContinue).Count -eq 19)

# --- Summary ---------------------------------------------------------------------------------
$total = ($log | Where-Object { $_ -match '^(PASS|FAIL):' }).Count
$summary = "Overall: {0} ({1} of {2} checks passed)" -f $(if ($script:failures) { 'FAIL' } else { 'PASS' }), ($total - $script:failures), $total
$log.Add($summary); Write-Output $summary
New-Item -ItemType Directory -Path (Split-Path $ResultFile) -Force | Out-Null
$log | Set-Content -Path $ResultFile -Encoding UTF8
if ($script:failures) { exit 1 }
exit 0   # the CI shell would otherwise exit with the last native command's code
