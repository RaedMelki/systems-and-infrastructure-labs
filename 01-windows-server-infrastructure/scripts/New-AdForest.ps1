<#
.SYNOPSIS
    Installs AD DS and creates a new forest (lab: mydomain.local).
.DESCRIPTION
    STATUS: Reconstructed. The lab report shows the result (forest mydomain.local,
    NetBIOS MYDOMAIN, DC SRV-DC1 at 192.168.56.10 with itself as DNS) but not the
    exact commands, which were run through Server Manager. This script reproduces the
    same result with the standard ADDSDeployment cmdlets.
.EXAMPLE
    $dsrm = Read-Host -AsSecureString 'DSRM password'
    .\New-AdForest.ps1 -DomainName mydomain.local -NetbiosName MYDOMAIN -SafeModePassword $dsrm
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][ValidatePattern('^[a-z0-9-]+(\.[a-z0-9-]+)+$')][string]$DomainName,
    [Parameter(Mandatory)][ValidateLength(1, 15)][string]$NetbiosName,
    [Parameter(Mandatory)][securestring]$SafeModePassword
)
$ErrorActionPreference = 'Stop'

if ($PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Install AD-Domain-Services')) {
    Install-WindowsFeature -Name AD-Domain-Services -IncludeManagementTools | Out-Null
}

if ($PSCmdlet.ShouldProcess($DomainName, 'Create new AD forest')) {
    Install-ADDSForest -DomainName $DomainName -DomainNetbiosName $NetbiosName `
        -SafeModeAdministratorPassword $SafeModePassword -InstallDns `
        -NoRebootOnCompletion:$false -Force
}
