<#
.SYNOPSIS
    Installs the DHCP role, authorises it in AD and creates an IPv4 scope.
.DESCRIPTION
    STATUS: Reconstructed. The lab report shows the scope wizard with the range
    192.168.56.50 - 192.168.56.200 /24. The defaults below match those values.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ScopeName = 'LAB-SCOPE',
    [ipaddress]$StartRange = '192.168.56.50',
    [ipaddress]$EndRange = '192.168.56.200',
    [ipaddress]$SubnetMask = '255.255.255.0',
    [ipaddress]$DnsServer = '192.168.56.10',
    [string]$DnsDomain = 'mydomain.local',
    [string]$DhcpServerFqdn = "$env:COMPUTERNAME.mydomain.local",
    [ipaddress]$DhcpServerIp = '192.168.56.10'
)
$ErrorActionPreference = 'Stop'

function ConvertTo-UInt32([ipaddress]$Address) {
    $b = $Address.GetAddressBytes(); [array]::Reverse($b); [BitConverter]::ToUInt32($b, 0)
}
$startN = ConvertTo-UInt32 $StartRange; $endN = ConvertTo-UInt32 $EndRange; $maskN = ConvertTo-UInt32 $SubnetMask
if (($startN -band $maskN) -ne ($endN -band $maskN)) { throw 'StartRange and EndRange are not in the same subnet.' }
if ($startN -gt $endN) { throw 'StartRange must be lower than EndRange.' }
$netBytes = [BitConverter]::GetBytes([uint32]($startN -band $maskN)); [array]::Reverse($netBytes)
$scopeId = [ipaddress]::new($netBytes)

if ($PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Install DHCP role')) {
    Install-WindowsFeature -Name DHCP -IncludeManagementTools | Out-Null
    Add-DhcpServerInDC -DnsName $DhcpServerFqdn -IPAddress $DhcpServerIp
}
if ($PSCmdlet.ShouldProcess($ScopeName, 'Create DHCP scope')) {
    Add-DhcpServerv4Scope -Name $ScopeName -StartRange $StartRange -EndRange $EndRange `
        -SubnetMask $SubnetMask -State Active
    Set-DhcpServerv4OptionValue -ScopeId $scopeId -DnsServer $DnsServer -DnsDomain $DnsDomain
}
