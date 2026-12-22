# Windows Server infrastructure

A small Active Directory environment built on Windows Server VMs: AD DS and DNS, DHCP,
Hyper-V Replica between two nested Hyper-V hosts, Windows Server Backup to a dedicated
disk, a copy of the backup to a storage server, a GPO, and an IIS site over HTTPS with
a backup script.

| | |
|---|---|
| **Source labs** | Practical exam, part 1 (Nov 2025: AD DS, DHCP, Hyper-V Replica), part 2 (domain join, Windows Server Backup) and part 3 (4 Dec 2025: storage server, backup copy, scheduled task); AD/GPO lab; IIS HTTPS lab; IIS backup lab |
| **What is original** | `scripts/original/`: commands and one script **transcribed** from report screenshots, with host names and one password replaced by placeholders |
| **What is reconstructed** | Every script in `scripts/`: the lab did most steps in the GUI consoles; these scripts reach the same result with PowerShell and are new code written in Dec 2026 |
| **Tested** | Static analysis and unit tests with mocked Windows cmdlets for all scripts; the share, IIS, backup and scheduled task scripts also **run on a real Windows Server 2025** in CI (24/24 checks, 22 Dec 2026). AD DS, DHCP, GPO and Hyper-V are unit-tested only (see [Test results](#test-results)) |

## Architecture

```mermaid
flowchart TB
    subgraph host["VMware Workstation host (laptop)"]
        subgraph net["Lab network 192.168.56.0/24, domain mydomain.local"]
            dc["SRV-DC1 (VM1) 192.168.56.10<br/>AD DS, DNS, DHCP<br/>scope .50 to .200"]
            hv1["Hyper-V host A<br/>(nested)"]
            hv2["Hyper-V host B<br/>(nested)"]
            bk["Backup server (VM3) 192.168.56.12<br/>Windows Server Backup<br/>dedicated disk E:<br/>daily WSB 12:00"]
            st["SRV-STORAGE 192.168.56.13<br/>C:\StorageShare (SMB)"]
            iis["IIS server<br/>HTTPS site + backup script"]
        end
    end
    hv1 -- "Hyper-V Replica<br/>Kerberos, HTTP 80<br/>TestVM" --> hv2
    bk -- "DailyBackup task 02:00<br/>copy WindowsImageBackup" --> st
    dc -.->|"Kerberos, DNS, GPO"| hv1
    dc -.-> hv2
    dc -.-> bk
    dc -.-> st
    dc -.-> iis
```

The machines and addresses come from the reports. Which two VMs ran nested Hyper-V is
shown in the reports only through masked host names, so the diagram names them A and B.

## What the lab showed (evidence)

| Step in the report | Screenshot |
|---|---|
| Domain `mydomain.local` in Active Directory Users and Computers | [01](evidence/01-ad-users-computers-domain.png) |
| DHCP scope wizard, range 192.168.56.50 to .200 | [02](evidence/02-dhcp-scope-wizard.png) |
| `Test-VMReplicationConnection` with Kerberos on port 80: successful | [03](evidence/03-test-vmreplicationconnection.png) |
| Replication health of TestVM: **Normal** on the primary and on the replica | [04](evidence/04-replication-health-primary.png), [05](evidence/05-replication-health-replica.png) |
| Planned Failover dialog (all steps still "Not Started") | [06](evidence/06-planned-failover-dialog.png) |
| Windows Server Backup run and the `WindowsImageBackup` folder | [07](evidence/07-wsb-manual-backup.png), [08](evidence/08-windowsimagebackup-folder.png) |
| `icacls` and `Grant-SmbShareAccess` on the storage share | [09](evidence/09-storage-share-permissions-ps.png) |
| Backup copy to `\\192.168.56.13\StorageShare` and `DailyBackup` task, State Ready | [10](evidence/10-backup-copy-scheduled-task.png) |
| WSB history: successful backups on 28/11/2025 and 04/12/2025 | [11](evidence/11-wsb-backup-history.png) |
| GPO "Block CMD Access": the command prompt is blocked on a client | [12](evidence/12-gpo-cmd-blocked.png) |
| IIS site served over HTTPS | [13](evidence/13-iis-https-site.png) |
| Result of the IIS backup script on the client share | [14](evidence/14-iis-backup-result.png) |

Screenshots are sanitized copies: host names other than the domain controller and the
storage server, MAC addresses, other private ranges and other people's names are masked.
The 192.168.56.0/24 range is the default VirtualBox host-only range and is left visible.

## Files

| File | Status | Purpose |
|---|---|---|
| `scripts/original/iis-backup.lab.ps1` | Transcribed | IIS backup script from the lab (password and host names replaced) |
| `scripts/original/storage-and-backup-copy.lab.ps1` | Transcribed | Storage share and backup-copy commands typed in the exam |
| `scripts/original/hyperv-replica.lab.ps1` | Transcribed | Hyper-V commands visible in the exam report |
| `scripts/New-AdForest.ps1` | Reconstructed | AD DS role and new forest with DNS |
| `scripts/New-DhcpScope.ps1` | Reconstructed | DHCP role, authorisation in AD, scope .50 to .200, DNS options; checks the range |
| `scripts/Enable-HyperVReplica.ps1` | Reconstructed | Replica server (Kerberos/80, only from the named primary) and replication of TestVM |
| `scripts/Invoke-PlannedFailover.ps1` | Reconstructed | The 5 steps of a planned failover; `-WhatIf` supported |
| `scripts/Set-WsbDailyPolicy.ps1` | Reconstructed | Daily bare-metal + system-state backup at 12:00 to a dedicated disk |
| `scripts/New-StorageShare.ps1` | Reconstructed, hardened | Share for one backup group only; no Everyone; SMB encryption |
| `scripts/Copy-BackupToShare.ps1` | Reconstructed | Backup copy with robocopy, a log file and an exit code the task can report |
| `scripts/Register-BackupCopyTask.ps1` | Reconstructed, hardened | `DailyBackup` at 02:00 as SYSTEM or a gMSA instead of a domain admin |
| `scripts/New-BlockCmdGpo.ps1` | Reconstructed | "Block CMD Access" GPO (`DisableCMD`) and its link, idempotent |
| `scripts/New-IisHttpsSite.ps1` | Reconstructed | IIS, certificate, HTTPS binding, HTTP binding removed |
| `scripts/Backup-IisServer.ps1` | Reconstructed from the transcribed script | Same 3 steps; password as SecureString, dated folders, exit code 1 on failure |
| `tests/` | New | Pester unit tests, Windows cmdlet stubs, test runner, saved results |
| `tests/integration/Invoke-WindowsIntegration.ps1` | New | Real run of 5 scripts on a disposable Windows Server (CI), 24 checks |

### Differences from the lab, on purpose

| In the lab | In the reconstructed scripts | Why |
|---|---|---|
| PFX password written in the script | `-PfxPassword` SecureString parameter, no default | No secret in source code |
| Share UI showed Everyone: Full Control | Only `BUILTIN\Administrators` (Full) and one backup group (Change); Everyone revoked | Least privilege |
| Task ran as `MYDOMAIN\Administrator` | SYSTEM or a gMSA | No domain-admin credentials stored in a task |
| `Copy-Item` with no log | `robocopy /MIR` with a log and exit code | Failures show in Task Scheduler; only changes are copied |
| Backup written into the same folder each time | One dated folder per run | An old good backup is not overwritten |

## Run it on your own lab

Prerequisites: Windows Server VMs (the reports do not show the Windows Server version,
so no version is claimed here), PowerShell 5.1 or 7, an administrator session, and for
Hyper-V Replica, nested virtualization enabled on the VMs that act as Hyper-V hosts.

```powershell
# Domain controller
$dsrm = Read-Host -AsSecureString 'DSRM password'
.\scripts\New-AdForest.ps1 -DomainName mydomain.local -NetbiosName MYDOMAIN -SafeModePassword $dsrm
.\scripts\New-DhcpScope.ps1 -WhatIf            # check, then run without -WhatIf

# Hyper-V Replica: replica host first, then primary
.\scripts\Enable-HyperVReplica.ps1 -Role Replica -PrimaryServer hv-a.mydomain.local
.\scripts\Enable-HyperVReplica.ps1 -Role Primary -ReplicaServer hv-b.mydomain.local
.\scripts\Invoke-PlannedFailover.ps1 -ReplicaServer hv-b.mydomain.local -WhatIf

# Backups
.\scripts\Set-WsbDailyPolicy.ps1 -TargetDiskNumber 1
.\scripts\New-StorageShare.ps1 -BackupGroup 'MYDOMAIN\BackupWriters'      # on the storage server
.\scripts\Register-BackupCopyTask.ps1 -Destination '\\SRV-STORAGE\StorageShare\WindowsImageBackup'

# GPO and IIS
.\scripts\New-BlockCmdGpo.ps1 -TargetOu 'OU=Lab-Users,DC=mydomain,DC=local'
.\scripts\New-IisHttpsSite.ps1 -HostName web.mydomain.local
$pfx = Read-Host -AsSecureString 'PFX password'
.\scripts\Backup-IisServer.ps1 -BackupRoot '\\CLIENT\BackupIIS' -CertificateSubject web.mydomain.local -PfxPassword $pfx
```

### Expected results

- `Get-ADDomain` returns `mydomain.local`; `Get-DhcpServerv4Scope` shows 192.168.56.50 to .200.
- `Measure-VMReplication -VMName TestVM` shows Health **Normal**; after the planned failover, TestVM runs on host B and replication is reversed.
- `Get-WBSummary` shows the last backup as successful; `Get-ScheduledTask DailyBackup` is Ready and its last result is 0.
- `Get-SmbShareAccess StorageShare` has no Everyone entry.
- On a client in the linked OU, after `gpupdate /force`, `cmd.exe` shows "The command prompt has been disabled by your administrator".
- `https://web.mydomain.local` opens; `http://` has no binding.

## Test results

Run on 21 Dec 2026 in a Linux container with PowerShell 7.7.1, Pester 5.9.1 and
PSScriptAnalyzer 1.25.0 (`tests/run.sh`; full output in [`tests/results/`](tests/results/)).

| Check | Result |
|---|---|
| PSScriptAnalyzer on `scripts/*.ps1`, all severities | **0 findings** |
| PSScriptAnalyzer on `scripts/original/` (information only) | 12 findings: 10 × `Write-Host`, 1 × plain-text `ConvertTo-SecureString`, 1 × missing BOM. Kept on purpose as a record |
| Pester unit tests | **52 passed, 0 failed** |

What the unit tests check: every script parses; no script contains a plain-text password;
each script calls the right cmdlets with the right parameters (for example Kerberos on
port 80, `DisableCMD` in the user policy key, no Everyone on the share, task as SYSTEM);
invalid input is refused (bad domain name, DHCP range across subnets, wrong time);
`-WhatIf` changes nothing; failures give a non-zero exit code; the IIS backup copies
real files to a dated folder in a temporary directory.

### Run on my laptop

Reported on 22 Dec 2026 (no log is stored in this repository): Pester **52 passed, 0 failed**;
PSScriptAnalyzer **0 findings** on the reconstructed scripts and 11 informational notices on
the integration script. The integration test itself has only run in CI, not on the laptop.

### Integration test on a real Windows Server

`tests/integration/Invoke-WindowsIntegration.ps1` runs five scripts for real, with no
mocks, on a disposable GitHub Actions `windows-latest` runner on every push. Last green
run: 22 Dec 2026, Windows Server 2025 Datacenter (build 26100), Windows PowerShell 5.1.
Result: **24 of 24 checks passed** ([log](tests/results/windows-integration.log)).

| Script | What was checked on Windows Server |
|---|---|
| `New-StorageShare.ps1` | SMB encryption on; Everyone removed; backup group has Change on the share and Modify on NTFS; inheritance from `C:\` removed; no access for Users |
| `New-IisHttpsSite.ps1` | IIS installed (about 5 min); only an HTTPS binding; page served; TLS 1.3 handshake serves the site certificate; page not served over plain HTTP |
| `Backup-IisServer.ps1` | Exit code 0; dated folder on the share (over SMB); `applicationHost.config` and site files saved; PFX exported and readable with its password |
| `Copy-BackupToShare.ps1` | 20 synthetic files copied with identical SHA-256; a deleted file is removed on the next mirror run; missing source returns exit code 2 |
| `Register-BackupCopyTask.ps1` | Task registered as SYSTEM, highest privileges, daily at 02:00; one manual run finished with result 0 and copied the files |

Three problems were found and fixed on the way: Windows PowerShell 5.1 turns a native
command's stderr into an error when `$ErrorActionPreference` is `Stop`; curl built with
Schannel does not print the protocol line the first check looked for (the check now
reads the TLS session with `SslStream`); and the CI shell exits with the last native
exit code unless the script ends with `exit 0`.

### Not verified

- **AD DS, DHCP, GPO and Hyper-V scripts have not been run on Windows Server.** They
  need a domain or nested virtualization, which a hosted CI runner does not offer, so
  they are covered by the mocked unit tests only. The share, IIS, backup and scheduled
  task scripts **were** run for real (see the integration test above).
- **Planned failover:** the lab report stops at the Planned Failover dialog with every
  step "Not Started". A completed failover was not captured, so it is not claimed.
- **Windows Server Backup:** the report text says the backup is of VM1, but the backup
  folder in the screenshots carries the backup server's own name, so the screenshots show
  a backup of the local server.
- **`C:\Scripts\Backup.ps1`**, run by the lab's `DailyBackup` task, is not shown in any
  screenshot. `Copy-BackupToShare.ps1` is a new script, not a copy of it.
- The Windows Server version is not stated in the reports (a client screenshot shows
  build 10.0.20348, which is the Windows Server 2022 build number).

## Limitations and next steps

- Next: run the AD DS, DHCP, GPO and Hyper-V scripts on Windows Server VMs in VMware
  Workstation (a domain controller and a member server), and record the result.
- Replace the self-signed IIS certificate with one from an internal AD CS authority.
