<#
.SYNOPSIS
    Configures Hyper-V Replica between two hosts (Kerberos over HTTP, port 80).
.DESCRIPTION
    STATUS: Reconstructed. The lab evidence shows the firewall rule, a successful
    Test-VMReplicationConnection (Kerberos, port 80) and replication health "Normal"
    for TestVM on both hosts. The replica-server settings and Enable-VMReplication were
    done in Hyper-V Manager; this script does the same with cmdlets.
    Run with -Role Replica on the replica host first, then -Role Primary on the primary.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][ValidateSet('Primary', 'Replica')][string]$Role,
    [string]$VMName = 'TestVM',
    [string]$ReplicaServer,
    [string]$PrimaryServer,
    [string]$ReplicaStoragePath = 'D:\Hyper-V\Replica',
    [ValidateRange(1, 65535)][int]$Port = 80
)
$ErrorActionPreference = 'Stop'

if ($Role -eq 'Replica') {
    if (-not $PrimaryServer) { throw 'PrimaryServer is required for the Replica role.' }
    if ($PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Enable replica server')) {
        Set-VMReplicationServer -ReplicationEnabled $true -AllowedAuthenticationType Kerberos `
            -KerberosAuthenticationPort $Port -ReplicationAllowedFromAnyServer $false
        # Only accept replication from the named primary (least privilege, not "any server").
        New-VMReplicationAuthorizationEntry -AllowedPrimaryServer $PrimaryServer `
            -ReplicaStorageLocation $ReplicaStoragePath -TrustGroup 'LAB'
        Enable-NetFirewallRule -DisplayName 'Hyper-V Replica HTTP Listener (TCP-In)'
    }
    return
}

if (-not $ReplicaServer) { throw 'ReplicaServer is required for the Primary role.' }
Test-VMReplicationConnection -ReplicaServerName $ReplicaServer -AuthenticationType Kerberos `
    -ReplicaServerPort $Port | Out-Null
if ($PSCmdlet.ShouldProcess($VMName, "Enable replication to $ReplicaServer")) {
    Enable-VMReplication -VMName $VMName -ReplicaServerName $ReplicaServer `
        -ReplicaServerPort $Port -AuthenticationType Kerberos -ReplicationFrequencySec 300
    Start-VMInitialReplication -VMName $VMName
}
