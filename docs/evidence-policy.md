# Evidence policy

How lab evidence is selected, sanitized and labelled in this repository.

## Sources

- My own lab reports (PDF/DOCX) from the Master's programme, 2025–2026.
- Files from my own lab folders (for example the original Vagrantfile).
- Nothing written by other students or by teachers is published. Course handouts and
  exam statements are not included.

## What is published

- **Selected screenshots only**, as sanitized copies. The original reports stay private
  and unchanged.
- Commands and scripts **transcribed** from screenshots, with secrets and host names
  replaced by `<PLACEHOLDERS>`.

## Sanitizing

1. Copy the screenshot; never edit the original.
2. Run [`tools/redact_screenshot.py`](../tools/redact_screenshot.py) (OCR-based masking of
   IP addresses, MAC addresses, host names, fingerprints, e-mail addresses, ids, and any
   extra names given with `--mask`).
3. **Look at every image by eye** and add boxes by hand where OCR missed something.
4. Left visible on purpose: the `192.168.56.0/24` VirtualBox host-only range (it is a
   default range and appears in the original Vagrantfile), the lab domain name
   `mydomain.local`, and generic lab host names such as `SRV-DC1` and `SRV-STORAGE`.

## Labels

Every file is labelled **Original**, **Transcribed**, **Reconstructed** or
**Documented** in its header and in the project README. Reconstructed code is never
presented as the code that was run in the lab.

## Claims

- A test result is written only when the test was run, with the date, the tools and the
  saved output in `tests/results/`.
- What could not be verified, and lab steps that failed, are listed in each README under
  **Not verified** or **What did not work**.
