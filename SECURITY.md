# Security

## Rules this repository follows

- **No secrets in the repository.** Passwords are passed at run time (PowerShell
  `SecureString` parameters, Docker secret files created locally and git-ignored, K3s join
  token read from a root-only file). Test-only values are labelled as such.
- **Secret scanning.** gitleaks runs before every commit and in CI over the whole history.
- **Sanitized evidence.** Screenshots are copies with addresses, host names, MAC addresses,
  user names and other people's names masked. See [docs/evidence-policy.md](docs/evidence-policy.md).
- **Least privilege** in the reconstructed code: no `Everyone` on shares, no `chmod 777`,
  NFS exports limited to named hosts, scheduled tasks not run as a domain admin,
  containers with dropped capabilities.
- **Lab weaknesses are shown, not hidden.** Where the original lab did something unsafe
  (a password in a script, a world-writable share), the transcribed file keeps it (with
  the secret replaced) and the README explains the fix.

## Reporting

If you find a secret or a personal detail that should not be here, please open an issue
without quoting the value, and it will be removed.
