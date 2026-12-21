<#
.SYNOPSIS
    Backs up the IIS configuration, the site files and the site certificate to a share.
.DESCRIPTION
    STATUS: Reconstructed from the transcribed lab script (original/iis-backup.lab.ps1).
    Same three steps (inetsrv\config, site folder, PFX export). Changes:
      - all paths and names are parameters;
      - the PFX password is a SecureString parameter, never written in the script;
      - each run goes to a dated folder, so an old backup is not overwritten;
      - the certificate is matched by thumbprint when given (Subject matching can find
        several certificates);
      - the script exits with code 1 if any step failed (the lab script exited 0).
.EXAMPLE
    $pfx = Read-Host -AsSecureString 'PFX password'
    .\Backup-IisServer.ps1 -BackupRoot \\CLIENT\BackupIIS -CertificateSubject web.mydomain.local -PfxPassword $pfx
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$BackupRoot,
    [string]$ConfigPath = "$env:windir\System32\inetsrv\config",
    [string]$SitePath = 'C:\IIS WEB',
    [string]$CertificateSubject,
    [string]$CertificateThumbprint,
    [Parameter(Mandatory)][securestring]$PfxPassword
)
$ErrorActionPreference = 'Stop'
$failed = 0

$target = Join-Path $BackupRoot ('IIS-{0:yyyyMMdd-HHmmss}' -f (Get-Date))
try {
    New-Item -ItemType Directory -Path $target -Force | Out-Null
} catch {
    Write-Error "Cannot create $target. Check the share and its permissions. $($_.Exception.Message)" -ErrorAction Continue
    exit 1
}

foreach ($step in @(
        @{ Name = 'IIS configuration'; Source = $ConfigPath; Dest = 'IIS_Config' },
        @{ Name = 'Site files'; Source = $SitePath; Dest = 'Site_Web' })) {
    try {
        Copy-Item -Path $step.Source -Destination (Join-Path $target $step.Dest) -Recurse -Force
        Write-Output "$($step.Name) saved to $(Join-Path $target $step.Dest)"
    } catch {
        Write-Warning "$($step.Name) failed: $($_.Exception.Message)"; $failed++
    }
}

$certs = @(Get-ChildItem -Path Cert:\LocalMachine\My | Where-Object {
        if ($CertificateThumbprint) { $_.Thumbprint -eq $CertificateThumbprint }
        elseif ($CertificateSubject) { $_.Subject -like "*$CertificateSubject*" }
        else { $false }
    })
if ($certs.Count -eq 1) {
    try {
        $pfxPath = Join-Path $target 'site-certificate.pfx'
        Export-PfxCertificate -Cert $certs[0].PSPath -FilePath $pfxPath -Password $PfxPassword -Force | Out-Null
        Write-Output "Certificate $($certs[0].Thumbprint) exported to $pfxPath"
    } catch {
        Write-Warning "Certificate export failed: $($_.Exception.Message)"; $failed++
    }
} else {
    Write-Warning "Expected exactly 1 matching certificate, found $($certs.Count). Certificate not exported."
    $failed++
}

if ($failed -gt 0) { Write-Warning "$failed step(s) failed. Backup folder: $target"; exit 1 }
Write-Output "IIS backup complete: $target"
exit 0
