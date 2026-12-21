#!/usr/bin/env python3
"""Mask sensitive text in a screenshot before it is published.

The image is read with OCR (Tesseract) and every word that matches a pattern is covered
with a dark box: IPv4 addresses, MAC addresses, IPv6 link-local addresses, automatic
Windows host names (WIN-XXXXX), key fingerprints, e-mail addresses and long hex ids.
Extra regular expressions (for example people's names) can be passed with --mask.

OCR can miss text. Always look at every output image before publishing it, and draw
extra boxes by hand where needed. Originals are never modified: write to a new file.

Usage:
  redact_screenshot.py IN.png OUT.png [--mask REGEX ...] [--keep-range 192.168.56.]
Requires: Pillow, pytesseract and the tesseract binary.
"""
import argparse
import os
import re

import pytesseract
from PIL import Image, ImageDraw

DEFAULT_PATTERNS = [
    r"\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}",                         # IPv4
    r"(^|[^\d.])(192\.168|10\.\d{1,3}|172\.(1[6-9]|2\d|3[01]))\.\d{1,3}",  # partial private IPv4
    r"([0-9A-Fa-f]{2}[:-]){4,}[0-9A-Fa-f]{2}",                     # MAC address
    r"(?i)fe80|[0-9a-f]{1,4}::[0-9a-f:]*",                         # IPv6
    r"(?i)WIN-[A-Z0-9]{5,}",                                        # automatic Windows host name
    r"SHA256:|(?=[A-Za-z0-9+]*\d)(?=[A-Za-z0-9+]*[A-Z])[A-Za-z0-9+]{32,}",  # fingerprints, keys
    r"(?i)[a-z0-9._%+-]+@[a-z0-9-]+\.[a-z]{2,}",                    # e-mail address
    r"^(?=.*\d)[0-9a-f]{12,}$",                                     # hex ids, hashes
]


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("src")
    ap.add_argument("dst")
    ap.add_argument("--mask", action="append", default=[], help="extra regex to mask (case-sensitive)")
    ap.add_argument("--keep-range", action="append", default=[],
                    help="IPv4 prefix to leave visible, e.g. 192.168.56.")
    args = ap.parse_args()
    if os.path.abspath(args.src) == os.path.abspath(args.dst):
        ap.error("write to a new file; the original must stay unchanged")

    patterns = [re.compile(p) for p in DEFAULT_PATTERNS + args.mask]
    img = Image.open(args.src).convert("RGB")
    scale = int(os.environ.get("SCALE", 2 if max(img.size) < 1600 else 1))
    big = img.resize((img.width * scale, img.height * scale), Image.LANCZOS)
    data = pytesseract.image_to_data(big, output_type=pytesseract.Output.DICT, config="--psm 11")

    draw = ImageDraw.Draw(img)
    count = 0
    for i, word in enumerate(data["text"]):
        word = word.strip()
        if not word or any(word.startswith(k) for k in args.keep_range):
            continue
        if any(p.search(word) for p in patterns):
            x, y, w, h = (v // scale for v in (data["left"][i], data["top"][i], data["width"][i], data["height"][i]))
            draw.rectangle([x - 2, y - 2, x + w + 2, y + h + 2], fill=(20, 20, 20))
            count += 1
    img.save(args.dst)
    print(f"{args.dst}: {count} area(s) masked. Check the image by eye before publishing.")


if __name__ == "__main__":
    main()
