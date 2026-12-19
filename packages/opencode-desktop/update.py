"""Update script for opencode-desktop.

Custom updater needed because a version bump changes four dependency hashes
(node_modules, the Cargo vendor directory, and the source and Zig dependencies
of libghostty-vt), and libghostty-vt's pin lives in upstream's Rust sources.
"""

import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "scripts"))

from updater import (
    calculate_url_hash,
    fetch_github_latest_release,
    load_hashes,
    save_hashes,
    should_update,
    update_dependency_hash,
)
from updater.hash import DUMMY_SHA256_HASH, hex_to_sri
from updater.http import fetch_text

HASHES_FILE = Path(__file__).parent / "hashes.json"

OWNER = "anomalyco"
REPO = "opencode"
TERMINAL_BUILD_SUPPORT = "packages/desktop/crates/terminal/build_support.rs"


def rust_const(source: str, name: str) -> str:
    """Return the value of a `const NAME: &str` in Rust source."""
    match = re.search(rf'\bconst {name}: &str =\s*"([^"]+)";', source)
    if not match:
        msg = f"Could not find `{name}` in {TERMINAL_BUILD_SUPPORT}"
        raise ValueError(msg)
    return match.group(1)


def main() -> None:
    """Update the opencode-desktop package."""
    current = load_hashes(HASHES_FILE)["version"]
    latest = fetch_github_latest_release(OWNER, REPO)

    print(f"Current: {current}, Latest: {latest}")

    if not should_update(current, latest):
        print("Already up to date")
        return

    print(f"Updating opencode-desktop from {current} to {latest}")

    build_support = fetch_text(
        f"https://raw.githubusercontent.com/{OWNER}/{REPO}/v{latest}/{TERMINAL_BUILD_SUPPORT}"
    )
    source_url = f"https://github.com/{OWNER}/{REPO}/archive/refs/tags/v{latest}.tar.gz"

    data = {
        "version": latest,
        "hash": calculate_url_hash(source_url, unpack=True),
        "nodeModulesHash": DUMMY_SHA256_HASH,
        "cargoHash": DUMMY_SHA256_HASH,
        "ghosttyVersion": rust_const(build_support, "GHOSTTY_VERSION"),
        "ghosttyCommit": rust_const(build_support, "GHOSTTY_COMMIT"),
        "ghosttyHash": hex_to_sri(rust_const(build_support, "GHOSTTY_TARBALL_SHA256")),
        "zigDepsHash": DUMMY_SHA256_HASH,
    }
    save_hashes(HASHES_FILE, data)

    for attr, key in (
        ("cli.node_modules", "nodeModulesHash"),
        ("cargoDeps", "cargoHash"),
        ("libghostty-vt.zigDeps", "zigDepsHash"),
    ):
        print(f"Calculating {key}...")
        update_dependency_hash(f".#opencode-desktop.{attr}", key, HASHES_FILE, data)

    print(f"Updated opencode-desktop to {latest}")


if __name__ == "__main__":
    main()
