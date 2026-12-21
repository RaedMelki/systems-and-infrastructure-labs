# Stub definitions for Windows-only cmdlets, so the scripts can be tested with Pester
# on any OS (including Linux CI). Every stub throws: a test fails if a script calls a
# Windows cmdlet that the test did not mock. Parameter names match the real cmdlets.
function Stub { throw "Not mocked: $($MyInvocation.MyCommand.Name)" }

function Install-WindowsFeature { param($Name, [switch]$IncludeManagementTools, [switch]$IncludeAllSubFeature, [switch]$Restart) Stub }
function Install-ADDSForest { param($DomainName, $DomainNetbiosName, $SafeModeAdministratorPassword, [switch]$InstallDns, [switch]$NoRebootOnCompletion, [switch]$Force) Stub }
function Add-DhcpServerInDC { param($DnsName, $IPAddress) Stub }
function Add-DhcpServerv4Scope { param($Name, $StartRange, $EndRange, $SubnetMask, $State) Stub }
function Set-DhcpServerv4OptionValue { param($ScopeId, $DnsServer, $DnsDomain) Stub }
function Set-VMReplicationServer { param($ReplicationEnabled, $AllowedAuthenticationType, $KerberosAuthenticationPort, $ReplicationAllowedFromAnyServer) Stub }
function New-VMReplicationAuthorizationEntry { param($AllowedPrimaryServer, $ReplicaStorageLocation, $TrustGroup) Stub }
function Enable-NetFirewallRule { param($DisplayName) Stub }
function Test-VMReplicationConnection { param($ReplicaServerName, $AuthenticationType, $ReplicaServerPort) Stub }
function Enable-VMReplication { param($VMName, $ReplicaServerName, $ReplicaServerPort, $AuthenticationType, $ReplicationFrequencySec) Stub }
function Start-VMInitialReplication { param($VMName) Stub }
function Stop-VM { param($Name, $ComputerName) Stub }
function Start-VMFailover { [CmdletBinding(SupportsShouldProcess)] param($VMName, $ComputerName, [switch]$Prepare) Stub }
function Set-VMReplication { param($VMName, $ComputerName, [switch]$Reverse) Stub }
function Start-VM { param($Name, $ComputerName) Stub }
function Get-WBDisk { Stub }
function New-WBPolicy { Stub }
function Add-WBBareMetalRecovery { param($Policy) Stub }
function Add-WBSystemState { param($Policy) Stub }
function New-WBBackupTarget { param($Disk) Stub }
function Add-WBBackupTarget { param($Policy, $Target) Stub }
function Set-WBSchedule { param($Policy, $Schedule) Stub }
function Set-WBPolicy { param($Policy, [switch]$Force) Stub }
function icacls { param([Parameter(ValueFromRemainingArguments)]$Arguments) Stub }
function robocopy { param([Parameter(ValueFromRemainingArguments)]$Arguments) Stub }
function Get-SmbShare { [CmdletBinding()] param($Name) Stub }
function New-SmbShare { param($Name, $Path, $FullAccess, $ChangeAccess, $EncryptData) Stub }
function Revoke-SmbShareAccess { param($Name, $AccountName, [switch]$Force) Stub }
function New-ScheduledTaskAction { param($Execute, $Argument) Stub }
function New-ScheduledTaskTrigger { param([switch]$Daily, $At) Stub }
function New-ScheduledTaskPrincipal { param($UserId, $LogonType, $RunLevel) Stub }
function Register-ScheduledTask { param($TaskName, $Action, $Trigger, $Principal, [switch]$Force) Stub }
function Get-GPO { [CmdletBinding()] param($Name) Stub }
function New-GPO { param($Name, $Comment) Stub }
function Set-GPRegistryValue { param($Name, $Key, $ValueName, $Type, $Value) Stub }
function Get-GPInheritance { param($Target) Stub }
function New-GPLink { param($Name, $Target, $LinkEnabled) Stub }
function Get-Website { param($Name) Stub }
function New-Website { param($Name, $PhysicalPath, $Port, $HostHeader, [switch]$Ssl) Stub }
function Get-WebBinding { param($Name, $Protocol) Stub }
function Remove-WebBinding { param([Parameter(ValueFromPipeline)]$InputObject) process { Stub } }
function New-SelfSignedCertificate { param($DnsName, $CertStoreLocation, $KeyExportPolicy, $NotAfter) Stub }
function Export-PfxCertificate { param($Cert, $FilePath, $Password, [switch]$Force) Stub }
