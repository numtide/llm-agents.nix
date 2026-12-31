"""Update both editions of New Qoder from their official release manifests."""

import json
import re
import subprocess
from pathlib import Path
from urllib.request import urlopen

from updater import load_hashes, save_hashes, should_update
from updater.hash import hex_to_sri

PLATFORMS = {
    "x86_64-linux": ("latest-linux.yml", "-linux-amd64.deb"),
    "aarch64-linux": ("latest-linux-arm64.yml", "-linux-arm64.deb"),
    "aarch64-darwin": ("latest-mac.yml", "-mac-arm64.zip"),
}


def update(package_dir: Path, manifest_host: str, asset_host: str, name: str) -> None:
    """Update all platform pins after validating the edition and release paths."""
    hashes_file = package_dir / "hashes.json"
    data = load_hashes(hashes_file)
    for platform, (manifest_name, suffix) in PLATFORMS.items():
        manifest_url = f"https://{manifest_host}/qoder-app/releases/{manifest_name}"
        with urlopen(manifest_url, timeout=30) as response:
            raw = response.read()
        manifest = json.loads(
            subprocess.check_output(["yq", "-o=json", ".", "-"], input=raw)
        )
        version = manifest["version"]
        if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
            msg = f"Unexpected release version: {version}"
            raise ValueError(msg)

        path = f"/qoder-app/releases/{version}/{name}{suffix}"
        matches = [
            entry
            for entry in manifest["files"]
            if entry["url"] == f"https://{asset_host}{path}"
        ]
        if len(matches) != 1 or not re.fullmatch(
            r"[0-9a-fA-F]{64}", matches[0]["sha256"]
        ):
            msg = f"Expected one checksummed asset at {path}"
            raise ValueError(msg)

        current = data["sources"].get(platform)
        if current is None or should_update(current["version"], version):
            data["sources"][platform] = {
                "version": version,
                "url": matches[0]["url"],
                "hash": hex_to_sri(matches[0]["sha256"]),
            }

    save_hashes(hashes_file, data)
