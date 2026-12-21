<#
.SYNOPSIS
    Creates the backup storage share with least-privilege NTFS and SMB permissions.
.DESCRIPTION
    STATUS: Reconstructed (hardened). The lab used C:\StorageShare with icacls Modify and
    Grant-SmbShareAccess Full for the Administrator, and the share UI showed
    "Everyone: Full Control". This version:
      - removes Everyone from the share,
      - gives Change on the share and Modify on NTFS only to one backup group,
      - keeps Full Control for SYSTEM and Administrators,
      - turns on SMB encryption for the share.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Path = 'C:\StorageShare',
    [string]$ShareName = 'StorageShare',
    [Parameter(Mandatory)][string]$BackupGroup   # e.g. MYDOMAIN\BackupWriters
)
$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $Path)) {
    if ($PSCmdlet.ShouldProcess($Path, 'Create folder')) { New-Item -ItemType Directory -Path $Path | Out-Null }
}

if ($PSCmdlet.ShouldProcess($Path, 'Set NTFS permissions')) {
    # Stop inheriting from C:\ (which grants Users read access), then grant explicitly.
    icacls $Path /inheritance:r /grant:r 'SYSTEM:(OI)(CI)F' 'BUILTIN\Administrators:(OI)(CI)F' "${BackupGroup}:(OI)(CI)M"
    if ($LASTEXITCODE -ne 0) { throw "icacls failed with exit code $LASTEXITCODE" }
}

if ($PSCmdlet.ShouldProcess($ShareName, 'Create SMB share')) {
    if (-not (Get-SmbShare -Name $ShareName -ErrorAction SilentlyContinue)) {
        New-SmbShare -Name $ShareName -Path $Path -FullAccess 'BUILTIN\Administrators' `
            -ChangeAccess $BackupGroup -EncryptData $true | Out-Null
    }
    Revoke-SmbShareAccess -Name $ShareName -AccountName 'Everyone' -Force | Out-Null
}
