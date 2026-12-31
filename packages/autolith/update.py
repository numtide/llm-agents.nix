"""Update autolith and re-vendor the Nix code its package.nix imports."""

import json
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "scripts"))

from updater import (
    HashesJsonStore,
    fetch_github_latest_release,
    should_update,
    update_dependency_hash,
)
from updater.nix import nix_command

PACKAGE_DIR = Path(__file__).parent
HASHES = PACKAGE_DIR / "hashes.json"
UPSTREAM = PACKAGE_DIR / "upstream"
OWNER = "lambda-symbolics"
REPO = "autolith"

# The files that nix/package.nix reads at evaluation time.
METADATA = re.compile(r'metadataSource \+ "/([^"]+)"')


def vendor(source: Path) -> None:
    """Replace ./upstream with upstream's Nix files and the metadata they read."""
    shutil.rmtree(UPSTREAM, ignore_errors=True)
    (UPSTREAM / "nix").mkdir(parents=True)
    for path in (source / "nix").glob("*.nix"):
        shutil.copyfile(path, UPSTREAM / "nix" / path.name)
    for name in METADATA.findall((source / "nix/package.nix").read_text()):
        target = UPSTREAM / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / name, target)


def main() -> None:
    """Update to the latest tagged release."""
    store = HashesJsonStore(HASHES)
    data = store.read()
    current = data["version"]
    latest = fetch_github_latest_release(OWNER, REPO)
    print(f"Current: {current}, Latest: {latest}")
    if not should_update(current, latest):
        print("Already up to date")
        return

    prefetch = nix_command(
        ["flake", "prefetch", "--json", f"github:{OWNER}/{REPO}/v{latest}"]
    )
    source = json.loads(prefetch.stdout)
    vendor(Path(source["storePath"]))
    data |= {"version": latest, "hash": source["hash"]}
    store.write(data)
    # path: also sees new files in ./upstream that git does not track yet.
    update_dependency_hash(
        "path:.#autolith.defingerprinterNative",
        "defingerprinterCargoHash",
        HASHES,
        data,
    )
    print(f"Updated to {latest}")


if __name__ == "__main__":
    main()
