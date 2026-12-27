#!/usr/bin/env python3
"""Adds a signed version number to each download in the update feed.

For every <enclosure>, signs "specter\\n<version>\\n<edSignature>\\n" with Sparkle's sign_update and
puts the result on it as wolfbyte:versionSignature, so an older signed build can't be passed off as
a newer one. Reads the Sparkle private key on stdin.

  version-signature.py <appcast.xml> <path to sign_update>
"""
import os, re, subprocess, sys, tempfile

NAMESPACE = 'xmlns:wolfbyte="https://wolfbyte.works/appcast"'


def fail(msg):
    sys.exit(f"version-signature: {msg}")


def sign(text, key, sign_update):
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "v.txt")
        with open(path, "wb") as f:
            f.write(text.encode())
        out = subprocess.run([sign_update, "--ed-key-file", "-", "-p", path],
                             input=key, capture_output=True, text=True)
    if out.returncode or not out.stdout.strip():
        fail(f"sign_update failed: {out.stderr.strip()}")
    return out.stdout.strip()


def sign_item(item, key, sign_update):
    version = (re.search(r"<sparkle:shortVersionString>([^<]+)</sparkle:shortVersionString>", item)
               or re.search(r"<sparkle:version>([^<]+)</sparkle:version>", item))

    def add(match):
        signature = re.search(r'sparkle:edSignature="([^"]+)"', match[0])
        if not version or not signature:
            fail("a download in the feed has no version or no sparkle:edSignature")
        signed = sign(f"specter\n{version[1]}\n{signature[1]}\n", key, sign_update)
        return f'{match[1]} wolfbyte:versionSignature="{signed}"{match[2]}'

    return re.sub(r"(<enclosure\b[^>]*?)(\s*/?>)", add, item)


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    appcast, sign_update = sys.argv[1], sys.argv[2]
    key = sys.stdin.read()
    with open(appcast, encoding="utf-8", newline="") as f:
        feed = f.read()
    feed, items = re.subn(r"<item>.*?</item>", lambda m: sign_item(m[0], key, sign_update), feed, flags=re.S)
    feed, roots = re.subn(r"<rss\b", f"<rss {NAMESPACE}", feed, count=1)
    if not roots or not items or "wolfbyte:versionSignature=" not in feed:
        fail("no downloads found in the feed")
    with open(appcast, "w", encoding="utf-8", newline="") as f:
        f.write(feed)


if __name__ == "__main__":
    main()
