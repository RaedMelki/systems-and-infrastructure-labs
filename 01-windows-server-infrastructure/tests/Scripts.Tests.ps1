# Pester 5 tests for the reconstructed Windows Server scripts.
# These are unit tests: Windows cmdlets are replaced by mocks (see WindowsStubs.ps1),
# so they check the logic, the parameters passed and the safety rules, NOT a real
# Windows Server. Run: pwsh -c "Invoke-Pester ./tests -Output Detailed"

BeforeAll {
    . (Join-Path $PSScriptRoot 'WindowsStubs.ps1')
    $Scripts = Join-Path $PSScriptRoot '../scripts'
    $env:COMPUTERNAME = 'TESTHOST'
    $Secure = ConvertTo-SecureString 'test-only-not-a-secret' -AsPlainText -Force
}

Describe 'All scripts' {
    It '<_> parses without errors' -ForEach (Get-ChildItem (Join-Path $PSScriptRoot '../scripts') -Filter *.ps1 | ForEach-Object Name) {
        $errors = $null
        [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $Scripts $_), [ref]$null, [ref]$errors) | Out-Null
        $errors | Should -BeNullOrEmpty
    }
    It '<_> contains no plain-text password' -ForEach (Get-ChildItem (Join-Path $PSScriptRoot '../scripts') -Filter *.ps1 | ForEach-Object Name) {
        Get-Content (Join-Path $Scripts $_) -Raw | Should -Not -Match 'ConvertTo-SecureString\s+-String\s+"'
    }
}

Describe 'New-AdForest.ps1' {
    BeforeEach { Mock Install-WindowsFeature {}; Mock Install-ADDSForest {} }
    It 'creates the forest with DNS and the given NetBIOS name' {
        & "$Scripts/New-AdForest.ps1" -DomainName mydomain.local -NetbiosName MYDOMAIN -SafeModePassword $Secure
        Should -Invoke Install-WindowsFeature -Times 1 -ParameterFilter { $Name -eq 'AD-Domain-Services' }
        Should -Invoke Install-ADDSForest -Times 1 -ParameterFilter {
            $DomainName -eq 'mydomain.local' -and $DomainNetbiosName -eq 'MYDOMAIN' -and $InstallDns -and $SafeModeAdministratorPassword -is [securestring]
        }
    }
    It 'rejects an invalid domain name' {
        { & "$Scripts/New-AdForest.ps1" -DomainName 'bad domain' -NetbiosName X -SafeModePassword $Secure } | Should -Throw
    }
    It 'does nothing with -WhatIf' {
        & "$Scripts/New-AdForest.ps1" -DomainName mydomain.local -NetbiosName MYDOMAIN -SafeModePassword $Secure -WhatIf
        Should -Invoke Install-ADDSForest -Times 0
    }
}

Describe 'New-DhcpScope.ps1' {
    BeforeEach {
        Mock Install-WindowsFeature {}; Mock Add-DhcpServerInDC {}
        Mock Add-DhcpServerv4Scope {}; Mock Set-DhcpServerv4OptionValue {}
    }
    It 'creates the lab scope 192.168.56.50-200 and sets DNS options on 192.168.56.0' {
        & "$Scripts/New-DhcpScope.ps1"
        Should -Invoke Add-DhcpServerv4Scope -Times 1 -ParameterFilter {
            "$StartRange" -eq '192.168.56.50' -and "$EndRange" -eq '192.168.56.200' -and $State -eq 'Active'
        }
        Should -Invoke Set-DhcpServerv4OptionValue -Times 1 -ParameterFilter { "$ScopeId" -eq '192.168.56.0' -and "$DnsServer" -eq '192.168.56.10' }
    }
    It 'refuses a range that crosses subnets' {
        { & "$Scripts/New-DhcpScope.ps1" -StartRange 192.168.56.50 -EndRange 192.168.57.10 } | Should -Throw '*same subnet*'
        Should -Invoke Add-DhcpServerv4Scope -Times 0
    }
    It 'refuses a reversed range' {
        { & "$Scripts/New-DhcpScope.ps1" -StartRange 192.168.56.200 -EndRange 192.168.56.50 } | Should -Throw '*lower*'
    }
}

Describe 'Enable-HyperVReplica.ps1' {
    BeforeEach {
        Mock Set-VMReplicationServer {}; Mock New-VMReplicationAuthorizationEntry {}; Mock Enable-NetFirewallRule {}
        Mock Test-VMReplicationConnection {}; Mock Enable-VMReplication {}; Mock Start-VMInitialReplication {}
    }
    It 'replica role: Kerberos on port 80, only from the named primary, opens the firewall rule' {
        & "$Scripts/Enable-HyperVReplica.ps1" -Role Replica -PrimaryServer hv1.mydomain.local
        Should -Invoke Set-VMReplicationServer -Times 1 -ParameterFilter {
            $AllowedAuthenticationType -eq 'Kerberos' -and $KerberosAuthenticationPort -eq 80 -and $ReplicationAllowedFromAnyServer -eq $false
        }
        Should -Invoke New-VMReplicationAuthorizationEntry -Times 1 -ParameterFilter { $AllowedPrimaryServer -eq 'hv1.mydomain.local' }
        Should -Invoke Enable-NetFirewallRule -Times 1 -ParameterFilter { $DisplayName -eq 'Hyper-V Replica HTTP Listener (TCP-In)' }
        Should -Invoke Enable-VMReplication -Times 0
    }
    It 'primary role: tests the connection, then enables and starts replication' {
        & "$Scripts/Enable-HyperVReplica.ps1" -Role Primary -ReplicaServer hv2.mydomain.local
        Should -Invoke Test-VMReplicationConnection -Times 1 -ParameterFilter { $ReplicaServerName -eq 'hv2.mydomain.local' -and $ReplicaServerPort -eq 80 }
        Should -Invoke Enable-VMReplication -Times 1 -ParameterFilter { $VMName -eq 'TestVM' -and $AuthenticationType -eq 'Kerberos' }
        Should -Invoke Start-VMInitialReplication -Times 1
    }
    It 'stops when the connection test fails' {
        Mock Test-VMReplicationConnection { throw 'connection refused' }
        { & "$Scripts/Enable-HyperVReplica.ps1" -Role Primary -ReplicaServer hv2.mydomain.local } | Should -Throw
        Should -Invoke Enable-VMReplication -Times 0
    }
    It 'requires the partner server name' {
        { & "$Scripts/Enable-HyperVReplica.ps1" -Role Primary } | Should -Throw '*ReplicaServer*'
    }
}

Describe 'Invoke-PlannedFailover.ps1' {
    BeforeEach {
        $global:FailoverOrder = [System.Collections.Generic.List[string]]::new()
        Mock Stop-VM { $global:FailoverOrder.Add('Stop-VM') }
        Mock Start-VMFailover { $global:FailoverOrder.Add($(if ($Prepare) { 'Prepare' } else { 'Failover' })) }
        Mock Set-VMReplication { $global:FailoverOrder.Add('Reverse') }
        Mock Start-VM { $global:FailoverOrder.Add('Start-VM') }
    }
    It 'runs the 5 planned-failover steps in order' {
        & "$Scripts/Invoke-PlannedFailover.ps1" -ReplicaServer hv2.mydomain.local -Confirm:$false
        ($global:FailoverOrder -join ',') | Should -Be 'Stop-VM,Prepare,Failover,Reverse,Start-VM'
    }
    It 'does nothing with -WhatIf' {
        & "$Scripts/Invoke-PlannedFailover.ps1" -ReplicaServer hv2.mydomain.local -WhatIf
        $global:FailoverOrder.Count | Should -Be 0
    }
}

Describe 'Set-WsbDailyPolicy.ps1' {
    BeforeEach {
        Mock Get-WBDisk { [pscustomobject]@{ DiskNumber = 1 } }
        Mock New-WBPolicy { [pscustomobject]@{ Id = 'policy' } }
        Mock Add-WBBareMetalRecovery {}; Mock Add-WBSystemState {}; Mock New-WBBackupTarget { 'target' }
        Mock Add-WBBackupTarget {}; Mock Set-WBSchedule {}; Mock Set-WBPolicy {}
    }
    It 'schedules bare metal + system state daily at 12:00 by default' {
        & "$Scripts/Set-WsbDailyPolicy.ps1" -TargetDiskNumber 1 -Confirm:$false
        Should -Invoke Add-WBBareMetalRecovery -Times 1
        Should -Invoke Add-WBSystemState -Times 1
        Should -Invoke Set-WBSchedule -Times 1 -ParameterFilter { $Schedule.Hour -eq 12 -and $Schedule.Minute -eq 0 }
        Should -Invoke Set-WBPolicy -Times 1
    }
    It 'fails if the disk does not exist' {
        { & "$Scripts/Set-WsbDailyPolicy.ps1" -TargetDiskNumber 9 -Confirm:$false } | Should -Throw '*not found*'
        Should -Invoke Set-WBPolicy -Times 0
    }
    It 'rejects an invalid time' {
        { & "$Scripts/Set-WsbDailyPolicy.ps1" -TargetDiskNumber 1 -At '25:00' -Confirm:$false } | Should -Throw
    }
}

Describe 'New-StorageShare.ps1' {
    BeforeEach {
        Mock icacls { $global:IcaclsArgs = $Arguments; $global:LASTEXITCODE = 0 }
        Mock Get-SmbShare { $null }; Mock New-SmbShare {}; Mock Revoke-SmbShareAccess {}
    }
    It 'grants only the backup group (not Everyone), removes inheritance, encrypts the share' {
        $path = Join-Path $TestDrive 'StorageShare'
        & "$Scripts/New-StorageShare.ps1" -Path $path -BackupGroup 'MYDOMAIN\BackupWriters'
        Test-Path $path | Should -BeTrue
        $global:IcaclsArgs | Should -Contain '/inheritance:r'
        $global:IcaclsArgs | Should -Contain 'MYDOMAIN\BackupWriters:(OI)(CI)M'
        ($global:IcaclsArgs -join ' ') | Should -Not -Match 'Everyone'
        Should -Invoke New-SmbShare -Times 1 -ParameterFilter { $ChangeAccess -eq 'MYDOMAIN\BackupWriters' -and $EncryptData -eq $true -and $FullAccess -notcontains 'Everyone' }
        Should -Invoke Revoke-SmbShareAccess -Times 1 -ParameterFilter { $AccountName -eq 'Everyone' }
    }
    It 'stops if icacls fails' {
        Mock icacls { $global:LASTEXITCODE = 5 }
        { & "$Scripts/New-StorageShare.ps1" -Path $TestDrive -BackupGroup 'MYDOMAIN\BackupWriters' } | Should -Throw '*icacls failed*'
        Should -Invoke New-SmbShare -Times 0
    }
}

Describe 'Copy-BackupToShare.ps1' {
    BeforeEach {
        $src = Join-Path $TestDrive 'WindowsImageBackup'; New-Item -ItemType Directory $src -Force | Out-Null
        $logs = Join-Path $TestDrive 'logs'
    }
    It 'returns 0 and uses robocopy /MIR when the copy succeeds (code 1 = files copied)' {
        Mock robocopy { $global:RobocopyArgs = $Arguments; $global:LASTEXITCODE = 1 }
        & "$Scripts/Copy-BackupToShare.ps1" -Source $src -Destination '\\storage\StorageShare\WindowsImageBackup' -LogDirectory $logs | Out-Null
        $LASTEXITCODE | Should -Be 0
        $global:RobocopyArgs | Should -Contain '/MIR'
    }
    It 'returns 1 when robocopy reports a failure (code 8)' {
        Mock robocopy { $global:LASTEXITCODE = 8 }
        & "$Scripts/Copy-BackupToShare.ps1" -Source $src -Destination '\\storage\x' -LogDirectory $logs 2>$null | Out-Null
        $LASTEXITCODE | Should -Be 1
    }
    It 'returns 2 when the source is missing' {
        Mock robocopy {}
        & "$Scripts/Copy-BackupToShare.ps1" -Source (Join-Path $TestDrive 'nope') -Destination '\\storage\x' -LogDirectory $logs 2>$null | Out-Null
        $LASTEXITCODE | Should -Be 2
        Should -Invoke robocopy -Times 0
    }
}

Describe 'Register-BackupCopyTask.ps1' {
    BeforeEach {
        Mock New-ScheduledTaskAction { [pscustomobject]@{ Execute = $Execute; Argument = $Argument } }
        Mock New-ScheduledTaskTrigger { [pscustomobject]@{ At = $At } }
        Mock New-ScheduledTaskPrincipal { [pscustomobject]@{ UserId = $UserId; LogonType = $LogonType } }
        Mock Register-ScheduledTask {}
    }
    It 'registers DailyBackup at 02:00 as SYSTEM, not as a domain admin' {
        & "$Scripts/Register-BackupCopyTask.ps1" -Destination '\\storage\StorageShare\WindowsImageBackup'
        Should -Invoke New-ScheduledTaskTrigger -Times 1 -ParameterFilter { $Daily -and $At -eq '02:00' }
        Should -Invoke New-ScheduledTaskPrincipal -Times 1 -ParameterFilter { $UserId -eq 'NT AUTHORITY\SYSTEM' -and $LogonType -eq 'ServiceAccount' }
        Should -Invoke Register-ScheduledTask -Times 1 -ParameterFilter { $TaskName -eq 'DailyBackup' -and $Action.Argument -match 'Copy-BackupToShare.ps1' }
    }
    It 'uses LogonType Password for a gMSA' {
        & "$Scripts/Register-BackupCopyTask.ps1" -Destination '\\s\x' -RunAs 'MYDOMAIN\gmsa-backup$'
        Should -Invoke New-ScheduledTaskPrincipal -Times 1 -ParameterFilter { $LogonType -eq 'Password' }
    }
}

Describe 'New-BlockCmdGpo.ps1' {
    BeforeEach {
        Mock Get-GPO { $null }; Mock New-GPO { [pscustomobject]@{ DisplayName = $Name } }
        Mock Set-GPRegistryValue {}; Mock Get-GPInheritance { [pscustomobject]@{ GpoLinks = @() } }; Mock New-GPLink {}
    }
    It 'sets DisableCMD in the user policy key and links the GPO' {
        & "$Scripts/New-BlockCmdGpo.ps1" -TargetOu 'OU=Lab,DC=mydomain,DC=local'
        Should -Invoke New-GPO -Times 1 -ParameterFilter { $Name -eq 'Block CMD Access' }
        Should -Invoke Set-GPRegistryValue -Times 1 -ParameterFilter {
            $Key -eq 'HKCU\Software\Policies\Microsoft\Windows\System' -and $ValueName -eq 'DisableCMD' -and $Value -eq 2 -and $Type -eq 'DWord'
        }
        Should -Invoke New-GPLink -Times 1
    }
    It 'is idempotent: no new GPO or link if they already exist' {
        Mock Get-GPO { [pscustomobject]@{ DisplayName = 'Block CMD Access' } }
        Mock Get-GPInheritance { [pscustomobject]@{ GpoLinks = @([pscustomobject]@{ DisplayName = 'Block CMD Access' }) } }
        & "$Scripts/New-BlockCmdGpo.ps1" -TargetOu 'OU=Lab,DC=mydomain,DC=local'
        Should -Invoke New-GPO -Times 0
        Should -Invoke New-GPLink -Times 0
    }
}

Describe 'New-IisHttpsSite.ps1' {
    BeforeEach {
        Mock Install-WindowsFeature {}; Mock Import-Module {} -ParameterFilter { $Name -eq 'WebAdministration' }
        Mock New-SelfSignedCertificate { [pscustomobject]@{ Thumbprint = 'ABC123' } }
        Mock Get-Website { $null }; Mock New-Website {}; Mock Remove-WebBinding {}
        $global:BoundThumb = $null
        Mock Get-WebBinding {
            $b = [pscustomobject]@{ Protocol = $Protocol }
            $b | Add-Member ScriptMethod AddSslCertificate { param($t, $s) $global:BoundThumb = $t }
            $b
        }
    }
    It 'creates an HTTPS-only site bound to a new certificate' {
        & "$Scripts/New-IisHttpsSite.ps1" -HostName web.mydomain.local -PhysicalPath (Join-Path $TestDrive 'www')
        Should -Invoke New-SelfSignedCertificate -Times 1 -ParameterFilter { $DnsName -eq 'web.mydomain.local' }
        Should -Invoke New-Website -Times 1 -ParameterFilter { $Ssl -and $Port -eq 443 }
        $global:BoundThumb | Should -Be 'ABC123'
        Should -Invoke Remove-WebBinding -Times 1
    }
    It 'uses an existing certificate when a thumbprint is given' {
        & "$Scripts/New-IisHttpsSite.ps1" -HostName web.mydomain.local -PhysicalPath $TestDrive -CertificateThumbprint 'FFEE'
        Should -Invoke New-SelfSignedCertificate -Times 0
        $global:BoundThumb | Should -Be 'FFEE'
    }
}

Describe 'Backup-IisServer.ps1' {
    BeforeEach {
        $cfg = Join-Path $TestDrive 'inetsrv/config'; New-Item -ItemType Directory $cfg -Force | Out-Null
        Set-Content (Join-Path $cfg 'applicationHost.config') '<configuration />'
        $site = Join-Path $TestDrive 'site'; New-Item -ItemType Directory $site -Force | Out-Null
        Set-Content (Join-Path $site 'index.html') 'hello'
        $root = Join-Path $TestDrive 'share'
        Mock Get-ChildItem { @([pscustomobject]@{ Subject = 'CN=web.mydomain.local'; Thumbprint = 'AAA'; PSPath = 'Cert:\LocalMachine\My\AAA' },
                [pscustomobject]@{ Subject = 'CN=other'; Thumbprint = 'BBB'; PSPath = 'Cert:\LocalMachine\My\BBB' }) } -ParameterFilter { "$Path" -like 'Cert:*' }
        Mock Export-PfxCertificate {}
    }
    It 'copies config and site to a dated folder and exports the PFX with a SecureString' {
        & "$Scripts/Backup-IisServer.ps1" -BackupRoot $root -ConfigPath $cfg -SitePath $site -CertificateSubject web.mydomain.local -PfxPassword $Secure | Out-Null
        $LASTEXITCODE | Should -Be 0
        $dated = @(Get-Item -Path (Join-Path $root 'IIS-*'))   # Get-ChildItem is mocked for Cert:
        $dated.Count | Should -Be 1
        $dated.Name | Should -Match '^IIS-\d{8}-\d{6}$'
        Test-Path (Join-Path $dated.FullName 'IIS_Config/applicationHost.config') | Should -BeTrue
        Test-Path (Join-Path $dated.FullName 'Site_Web/index.html') | Should -BeTrue
        Should -Invoke Export-PfxCertificate -Times 1 -ParameterFilter { $Password -is [securestring] -and $Cert -like '*AAA' }
    }
    It 'returns 1 and exports nothing when several certificates match' {
        & "$Scripts/Backup-IisServer.ps1" -BackupRoot $root -ConfigPath $cfg -SitePath $site -CertificateSubject 'CN=' -PfxPassword $Secure 3>$null | Out-Null
        $LASTEXITCODE | Should -Be 1
        Should -Invoke Export-PfxCertificate -Times 0
    }
    It 'returns 1 when the site folder is missing' {
        & "$Scripts/Backup-IisServer.ps1" -BackupRoot $root -ConfigPath $cfg -SitePath (Join-Path $TestDrive 'missing') -CertificateThumbprint AAA -PfxPassword $Secure 3>$null | Out-Null
        $LASTEXITCODE | Should -Be 1
    }
    It 'has no PfxPassword default value' {
        (Get-Command "$Scripts/Backup-IisServer.ps1").Parameters['PfxPassword'].ParameterType | Should -Be ([securestring])
        Get-Content "$Scripts/Backup-IisServer.ps1" -Raw | Should -Not -Match 'AsPlainText'
    }
}
