"""Update proton-lumo to the newest release commit on upstream's default branch.

Upstream publishes neither tags nor GitHub releases. Each release lands as a
merge commit on the default branch, and package.json at that commit carries the
version.
"""

import json
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "scripts"))

from updater import fetch_json, fetch_text, should_update

PACKAGE_NIX = Path(__file__).parent / "package.nix"
OWNER = "ProtonLumo"
REPO = "lumo-desktop"
BRANCH = "master"
VERSION_RE = re.compile(r'^(  version = ")([^"]+)(";)$', re.MULTILINE)
REV_RE = re.compile(r'^(    rev = ")[0-9a-f]{40}(";)$', re.MULTILINE)
SEMVER_RE = re.compile(r"\d+\.\d+\.\d+")


def main() -> None:
    """Pin the newest release commit, then refresh the hashes derived from it."""
    text = PACKAGE_NIX.read_text()
    version_match = VERSION_RE.search(text)
    if version_match is None:
        msg = f"no version attribute found in {PACKAGE_NIX}"
        raise ValueError(msg)
    current = version_match.group(2)

    commit = fetch_json(f"https://api.github.com/repos/{OWNER}/{REPO}/commits/{BRANCH}")
    if not isinstance(commit, dict):
        msg = "unexpected GitHub API response"
        raise TypeError(msg)
    rev = commit["sha"]
    package = json.loads(
        fetch_text(
            f"https://raw.githubusercontent.com/{OWNER}/{REPO}/{rev}/package.json"
        )
    )
    latest = package["version"]
    if not SEMVER_RE.fullmatch(latest):
        msg = f"unexpected upstream version {latest!r}"
        raise ValueError(msg)

    print(f"Current: {current}, Latest: {latest} ({rev})")
    if not should_update(current, latest):
        print("Already up to date")
        return

    updated = VERSION_RE.sub(rf"\g<1>{latest}\g<3>", text, count=1)
    updated, replaced = REV_RE.subn(rf"\g<1>{rev}\g<2>", updated, count=1)
    if replaced != 1:
        msg = f"no 40-character rev attribute found in {PACKAGE_NIX}"
        raise ValueError(msg)

    try:
        PACKAGE_NIX.write_text(updated)
        # version=skip keeps the pins above and only recomputes the src, cargo and
        # npm hashes.
        subprocess.run(
            ["nix-update", "--flake", "proton-lumo", "--version=skip"],
            check=True,
        )
    except BaseException:
        # New pins with the old hashes would make the next run report "Already up
        # to date" and never repair them.
        PACKAGE_NIX.write_text(text)
        raise
    print(f"Updated to {latest}")


if __name__ == "__main__":
    main()
