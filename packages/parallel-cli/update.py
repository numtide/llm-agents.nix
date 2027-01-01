"""Update script for parallel-cli and its vendored Python dependencies."""

import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "scripts"))

from updater import (
    calculate_url_hash,
    fetch_github_latest_release,
    fetch_json,
    load_hashes,
    save_hashes,
    should_update,
)

HASHES_FILE = Path(__file__).parent / "hashes.json"

# Each tuple: hashes.json key (None = top-level), GitHub owner, GitHub repo.
PACKAGES = [
    (None, "parallel-web", "parallel-web-tools"),
    ("parallelWeb", "parallel-web", "parallel-sdk-python"),
]


def github_hash(owner: str, repo: str, version: str) -> str:
    """Prefetch the GitHub v-tagged release tarball hash."""
    url = f"https://github.com/{owner}/{repo}/archive/refs/tags/v{version}.tar.gz"
    return calculate_url_hash(url, unpack=True)


def update_sqlalchemy_bigquery(entry: dict[str, str]) -> bool:
    """Follow PyPI: upstream moved into the google-cloud-python monorepo."""
    info: Any = fetch_json("https://pypi.org/pypi/sqlalchemy-bigquery/json")
    current = entry["version"]
    latest = info["info"]["version"]
    print(f"sqlalchemy-bigquery: current={current}, latest={latest}")
    if not should_update(current, latest):
        return False
    sdist = next(u for u in info["urls"] if u["packagetype"] == "sdist")
    entry["version"] = latest
    entry["hash"] = calculate_url_hash(sdist["url"])
    return True


def main() -> None:
    """Update parallel-cli and vendored dependencies to latest releases."""
    data = load_hashes(HASHES_FILE)
    changed = False

    for key, owner, repo in PACKAGES:
        entry = data if key is None else data[key]
        current = entry["version"]
        latest = fetch_github_latest_release(owner, repo)
        print(f"{repo}: current={current}, latest={latest}")

        if should_update(current, latest):
            entry["version"] = latest
            entry["hash"] = github_hash(owner, repo, latest)
            changed = True

    changed |= update_sqlalchemy_bigquery(data["sqlalchemyBigquery"])

    if not changed:
        print("Already up to date")
        return

    save_hashes(HASHES_FILE, data)
    print(f"Updated parallel-cli to {data['version']}")


if __name__ == "__main__":
    main()
