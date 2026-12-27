"""Update autolith and re-vendor the Nix code its package.nix imports."""

import json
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
from updater.nix import nix_command, run_command

PACKAGE_DIR = Path(__file__).parent
HASHES = PACKAGE_DIR / "hashes.json"
UPSTREAM = PACKAGE_DIR / "upstream"
OWNER = "lambda-symbolics"
REPO = "autolith"

# nix/package.nix reads these at evaluation time.
METADATA = ["VERSION", "sbcl-minimum.version", "qlfile.lock", "native/fff/commit"]


def vendor(source: Path) -> None:
    """Replace ./upstream with upstream's nix/ and the metadata it reads."""
    shutil.rmtree(UPSTREAM, ignore_errors=True)
    shutil.copytree(source / "nix", UPSTREAM / "nix")
    for name in METADATA:
        target = UPSTREAM / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / name, target)
    # The store copy is read-only.
    for path in UPSTREAM.rglob("*"):
        path.chmod(0o755 if path.is_dir() else 0o644)
    # Keep the vendored files in treefmt's style, or the treefmt check fails.
    run_command(["nix", "fmt", "--", str(UPSTREAM)], cwd=PACKAGE_DIR.parent.parent)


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
    update_dependency_hash(
        ".#autolith.defingerprinterNative", "defingerprinterCargoHash", HASHES, data
    )
    print(f"Updated to {latest}")


if __name__ == "__main__":
    main()
