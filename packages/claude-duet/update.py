"""Update claude-duet from the app's Sparkle feed.

Anthropic publish the macOS app as a zip whose URL contains both the version
and an unrelated build number, so the whole URL is recorded in hashes.json.
"""

import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "scripts"))

from updater import calculate_url_hash, fetch_text, load_hashes, save_hashes
from updater.version import parse_version

FEED = "https://downloads.claude.ai/claude-duet/mac/appcast.xml"

# Releases withheld from the default channel point at not-offered.zip instead.
ENCLOSURE_RE = re.compile(
    r'<enclosure url="(https://downloads\.claude\.ai/claude-duet/mac/builds/'
    r'(\d+)/AiboMac-([\d.]+)\.zip)"'
)

HASHES_FILE = Path(__file__).parent / "hashes.json"


def main() -> None:
    """Refresh hashes.json when the feed offers another release."""
    releases = ENCLOSURE_RE.findall(fetch_text(FEED))
    if not releases:
        msg = f"No release found in {FEED}"
        raise RuntimeError(msg)

    url, _, version = max(releases, key=lambda r: (parse_version(r[2]), int(r[1])))

    if url == load_hashes(HASHES_FILE)["url"]:
        print("claude-duet: already up to date")
        return

    save_hashes(
        HASHES_FILE,
        {"version": version, "url": url, "hash": calculate_url_hash(url)},
    )
    print(f"Updated to {version}")


if __name__ == "__main__":
    main()
