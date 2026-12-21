<#
.SYNOPSIS
    Runs a Hyper-V Replica planned failover for one VM.
.DESCRIPTION
    STATUS: Reconstructed. The lab report shows the Planned Failover dialog with every
    step still "Not Started"; the completed failover was NOT captured. This script
    lists the documented steps of a planned failover. It has not been run on Hyper-V.
    Step 1-2 run on the primary host, step 3-5 on the replica host (via -ReplicaServer).
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [string]$VMName = 'TestVM',
    [Parameter(Mandatory)][string]$ReplicaServer
)
$ErrorActionPreference = 'Stop'

if (-not $PSCmdlet.ShouldProcess($VMName, "Planned failover to $ReplicaServer")) { return }

Stop-VM -Name $VMName                                   # 1. clean shutdown, no data loss
Start-VMFailover -VMName $VMName -Prepare -Confirm:$false  # 2. send last changes to replica
Start-VMFailover -VMName $VMName -ComputerName $ReplicaServer -Confirm:$false  # 3. fail over
Set-VMReplication -VMName $VMName -ComputerName $ReplicaServer -Reverse         # 4. reverse direction
Start-VM -Name $VMName -ComputerName $ReplicaServer                             # 5. start on replica
