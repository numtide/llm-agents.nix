"""Update autolith and the crane revision its upstream flake pins."""

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "scripts"))

from updater import (
    fetch_github_latest_release,
    fetch_json,
    fetch_text,
    should_update,
)
from updater.nix import nix_command

HASHES = Path(__file__).parent / "hashes.json"
OWNER = "lambda-symbolics"
REPO = "autolith"


def nar_hash(flake_ref: str) -> str:
    """Return the narHash builtins.fetchTree expects for a flake reference."""
    result = nix_command(["flake", "prefetch", "--json", flake_ref])
    return str(json.loads(result.stdout)["hash"])


def main() -> None:
    """Update to the latest tagged release."""
    data = json.loads(HASHES.read_text())
    current = data["version"]
    latest = fetch_github_latest_release(OWNER, REPO)
    print(f"Current: {current}, Latest: {latest}")
    if not should_update(current, latest):
        print("Already up to date")
        return

    commit = fetch_json(
        f"https://api.github.com/repos/{OWNER}/{REPO}/commits/v{latest}"
    )
    if not isinstance(commit, dict):
        msg = "unexpected GitHub API response"
        raise TypeError(msg)
    rev = commit["sha"]
    lock = fetch_text(
        f"https://raw.githubusercontent.com/{OWNER}/{REPO}/{rev}/flake.lock"
    )
    crane = json.loads(lock)["nodes"]["crane"]["locked"]

    HASHES.write_text(
        json.dumps(
            {
                "version": latest,
                "rev": rev,
                "narHash": nar_hash(f"github:{OWNER}/{REPO}/{rev}"),
                "crane": {"rev": crane["rev"], "narHash": crane["narHash"]},
            },
            indent=2,
        )
        + "\n"
    )
    print(f"Updated to {latest}")


if __name__ == "__main__":
    main()
