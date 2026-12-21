# Original lab commands (Transcribed)

These files contain commands **typed from screenshots** in my lab reports. They are kept
close to the original text so that the difference between what I ran in the lab and the
reconstructed scripts in `../` stays visible.

| File | Source | What was changed |
|---|---|---|
| `iis-backup.lab.ps1` | "Backup TP" report, 2 screenshots | Client host name, certificate host name and the PFX password replaced with placeholders |
| `storage-and-backup-copy.lab.ps1` | Exam lab part 3 (4 Dec 2025), screenshots c4 and c8 | Host names replaced with placeholders |
| `hyperv-replica.lab.ps1` | Exam lab part 1 (Nov 2025) | Replica host name replaced with a placeholder |

Known weaknesses of the originals, fixed in the reconstructed scripts:

- The PFX password was written in clear text in the script.
- The storage share UI showed **Everyone: Full Control**.
- `Backup.ps1`, called by the `DailyBackup` task, is not shown anywhere in the evidence.
- No logging and no non-zero exit code on failure.

These files are not linted or tested on purpose: they are a record, not code to run.
