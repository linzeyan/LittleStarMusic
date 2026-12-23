"""Give the screenshots exported from a UI test run their attachment names.

xcresulttool exports files as <UUID>.png and lists the attachment names in
manifest.json. This copies each named screenshot to <dir>/named/<name>.png, turning
"landscape-*" and "store-*" shots upright: XCUIScreen captures in the device's native (portrait)
orientation, with or without an EXIF orientation tag saying so.

Usage: python3 tools/name_shots.py build/ui-shots   (needs ImageMagick's `magick`)
"""

import json
import re
import shutil
import subprocess
import sys
from pathlib import Path


def main() -> int:
    shots = Path(sys.argv[1])
    named = shots / "named"
    shutil.rmtree(named, ignore_errors=True)
    named.mkdir()
    for test in json.loads((shots / "manifest.json").read_text()):
        for attachment in test["attachments"]:
            exported = attachment["exportedFileName"]
            match = re.match(r"(.+?)_\d+_[0-9A-F-]{36}\.png$", attachment["suggestedHumanReadableName"])
            if not match or not exported.endswith(".png"):
                continue
            target = named / f"{match.group(1)}.png"
            # Some runtimes tag the PNG with an EXIF orientation instead: apply it, so
            # the pixels are upright and no viewer (or App Store Connect) turns them again.
            subprocess.run(["magick", str(shots / exported), "-auto-orient", str(target)], check=True)
            size = subprocess.run(["magick", "identify", "-format", "%w %h", str(target)],
                                  check=True, capture_output=True, text=True).stdout.split()
            portrait = int(size[0]) < int(size[1])
            if match.group(1).startswith(("landscape", "store")) and portrait:
                subprocess.run(["magick", str(target), "-rotate", "-90", str(target)], check=True)
    print(f"{len(list(named.iterdir()))} screenshots → {named}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
