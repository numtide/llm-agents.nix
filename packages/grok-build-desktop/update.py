"""Pin stable Grok Build artifacts from Cursor's per-platform download API."""

import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))

from updater import (
    calculate_url_hash,
    fetch_json,
    load_hashes,
    save_hashes,
    should_update,
)

HASHES = Path(__file__).with_name("hashes.json")
FEED = "https://cursor.com/api/download?platform={platform}&releaseTrack=stable"
PLATFORMS = {
    "aarch64-darwin": ("darwin-arm64", "darwin/arm64/GrokBuild-darwin-arm64.dmg"),
    "aarch64-linux": ("linux-arm64", "linux/arm64/Cursor-{version}-aarch64.AppImage"),
    "x86_64-linux": ("linux-x64", "linux/x64/Cursor-{version}-x86_64.AppImage"),
}


def release(platform: str, artifact: str) -> tuple[str, str]:
    """Only accept the pinned build URL for the requested architecture."""
    data = fetch_json(FEED.format(platform=platform))
    if not isinstance(data, dict):
        msg = f"Expected a release object for {platform}"
        raise TypeError(msg)
    version, url = data.get("version"), data.get("downloadUrl")
    if not isinstance(version, str) or not re.fullmatch(r"\d+\.\d+\.\d+", version):
        msg = f"Unexpected release version: {version!r}"
        raise ValueError(msg)
    suffix = re.escape(artifact.format(version=version))
    pattern = r"https://downloads\.cursor\.com/production/[0-9a-f]{40}/" + suffix
    if not isinstance(url, str) or not re.fullmatch(pattern, url):
        msg = f"Unexpected download URL for {platform}: {url!r}"
        raise ValueError(msg)
    return version, url


def main() -> None:
    """Wait for all platforms to reach the same release before writing the pins."""
    current = load_hashes(HASHES)["version"]
    releases = {system: release(*spec) for system, spec in PLATFORMS.items()}
    versions = {version for version, _ in releases.values()}
    if len(versions) != 1:
        print(f"Waiting for a consistent stable release: {sorted(versions)}")
        return
    latest = versions.pop()
    if not should_update(current, latest):
        print(f"Already up to date: {current}")
        return
    sources = {
        system: {"url": url, "hash": calculate_url_hash(url)}
        for system, (_, url) in releases.items()
    }
    save_hashes(HASHES, {"version": latest, "sources": sources})
    print(f"Updated Grok Build to {latest}")


if __name__ == "__main__":
    main()
