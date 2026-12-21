# STATUS: Transcribed (commands visible in screenshots of the exam lab, part 1,
# 19-21 Nov 2025). Only the commands that are readable in the report are listed.
# Host names were replaced with <...> placeholders.

# On the Hyper-V hosts
Install-WindowsFeature -Name Hyper-V -IncludeManagementTools -Restart
Enable-NetFirewallRule -DisplayName "Hyper-V Replica HTTP Listener (TCP-In)"

# On VM2 (management tools)
Install-WindowsFeature -Name RSAT-Hyper-V-Tools -IncludeAllSubFeature
Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V -All

# Connection test (result in the report: successful)
Test-VMReplicationConnection -ReplicaServerName "<REPLICA>.mydomain.local" -AuthenticationType Kerberos -ReplicaServerPort 80
