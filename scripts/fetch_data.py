#!/usr/bin/env python3
"""Fetch the upstream data files that `build_table.py` needs.

Both sources are pinned by URL and checked for a minimum size, so a
truncated download fails loudly instead of silently producing a table with
holes in it.

    python3 scripts/fetch_data.py data/upstream

The files are large (~22 MB total) and are not committed: they are
intermediate artifacts. Only `src/data_table.mbt`, the generated output, is
checked in. `make data` runs both steps.
"""

import io
import json
import os
import sys
import urllib.request

UNIHAN_URL = "https://www.unicode.org/Public/UCD/latest/ucd/Unihan.zip"

#: yi-bai/ids is MIT licensed, which is the reason it was chosen over the
#: more common cjkvi data set: that one is GPLv2, and GPL data cannot be
#: redistributed inside an Apache-2.0 package.
IDS_BLOB_API = "https://api.github.com/repos/yi-bai/ids/contents/ids_lv2.txt"
IDS_BLOB_URL = "https://api.github.com/repos/yi-bai/ids/git/blobs/{sha}"

MIN_UNIHAN_BYTES = 5 * 1024 * 1024
MIN_IDS_BYTES = 500 * 1024

ZIP_MEMBERS = [
    "Unihan_IRGSources.txt",
]


def fetch(url, min_bytes, description):
    request = urllib.request.Request(url, headers={"User-Agent": "hanziglyph-build/1.0"})
    with urllib.request.urlopen(request, timeout=120) as response:
        payload = response.read()
    if len(payload) < min_bytes:
        raise SystemExit(
            "{}: got {} bytes, expected at least {}. The download was "
            "truncated or the upstream moved.".format(description, len(payload), min_bytes)
        )
    return payload


def fetch_unihan(target_dir):
    import zipfile

    print("fetching Unihan ...")
    payload = fetch(UNIHAN_URL, MIN_UNIHAN_BYTES, "Unihan.zip")
    archive = zipfile.ZipFile(io.BytesIO(payload))
    for member in ZIP_MEMBERS:
        data = archive.read(member)
        path = os.path.join(target_dir, member)
        with io.open(path, "wb") as handle:
            handle.write(data)
        print("  {} ({} bytes)".format(member, len(data)))


def fetch_ids(target_dir):
    print("fetching ids_lv2.txt ...")
    # The Contents API elides `content` for files over 1 MiB, so resolve the
    # blob SHA first and then ask the blobs endpoint, which returns the full
    # base64 payload.
    meta = json.loads(
        fetch(IDS_BLOB_API, 10, "ids_lv2.txt metadata").decode("utf-8")
    )
    sha = meta["sha"]
    import base64

    blob = json.loads(fetch(IDS_BLOB_URL.format(sha=sha), MIN_IDS_BYTES, "ids_lv2.txt blob").decode("utf-8"))
    data = base64.b64decode(blob["content"])
    if len(data) < MIN_IDS_BYTES:
        raise SystemExit("ids_lv2.txt: decoded to {} bytes, too small".format(len(data)))
    path = os.path.join(target_dir, "ids_lv2.txt")
    with io.open(path, "wb") as handle:
        handle.write(data)
    print("  ids_lv2.txt ({} bytes)".format(len(data)))


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    target_dir = sys.argv[1]
    os.makedirs(target_dir, exist_ok=True)
    fetch_unihan(target_dir)
    fetch_ids(target_dir)
    print("done -> {}".format(target_dir))
    return 0


if __name__ == "__main__":
    sys.exit(main())
