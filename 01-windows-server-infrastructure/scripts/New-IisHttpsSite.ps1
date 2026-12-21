<#
.SYNOPSIS
    Installs IIS and publishes a site over HTTPS with a certificate.
.DESCRIPTION
    STATUS: Reconstructed. The lab report shows an IIS site served over HTTPS from
    C:\IIS WEB with a self-signed certificate, set up in IIS Manager. This script does
    the same with the WebAdministration module and also removes the plain HTTP binding.
    A self-signed certificate is for the lab only; use a CA-issued one in production.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$SiteName = 'LabSite',
    [string]$PhysicalPath = 'C:\IIS WEB',
    [Parameter(Mandatory)][string]$HostName,
    [int]$Port = 443,
    [string]$CertificateThumbprint   # use an existing certificate; otherwise a self-signed one is made
)
$ErrorActionPreference = 'Stop'

if ($PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Install IIS')) {
    Install-WindowsFeature -Name Web-Server -IncludeManagementTools | Out-Null
}
Import-Module WebAdministration

if (-not (Test-Path -LiteralPath $PhysicalPath)) { New-Item -ItemType Directory -Path $PhysicalPath | Out-Null }

if (-not $CertificateThumbprint) {
    $cert = New-SelfSignedCertificate -DnsName $HostName -CertStoreLocation 'Cert:\LocalMachine\My' `
        -KeyExportPolicy Exportable -NotAfter (Get-Date).AddYears(1)
    $CertificateThumbprint = $cert.Thumbprint
}

if ($PSCmdlet.ShouldProcess($SiteName, "Create HTTPS site on port $Port")) {
    if (-not (Get-Website -Name $SiteName)) {
        New-Website -Name $SiteName -PhysicalPath $PhysicalPath -Port $Port -HostHeader $HostName -Ssl | Out-Null
    }
    $binding = Get-WebBinding -Name $SiteName -Protocol https
    $binding.AddSslCertificate($CertificateThumbprint, 'My')
    Get-WebBinding -Name $SiteName -Protocol http | Remove-WebBinding
}
