"""Update script for omlx.

package.nix builds uv.lock with uv2nix, so a new release means a new lock,
not a new hash. This script

1. points [tool.uv.sources] in pyproject.toml at the new tag,
2. copies oMLX's own [tool.uv] override-dependencies at that tag between the
   "upstream overrides" markers in pyproject.toml (uv applies a project's
   overrides only when it is the project being locked, so oMLX's git pins of
   mlx and mlx-lm are lost unless they are repeated here), and
3. regenerates uv.lock with every dependency re-resolved.

The current version is read from uv.lock rather than evaluated: the package
is aarch64-darwin only and the lock is platform-independent.
"""

import re
import subprocess
import sys
import tomllib
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "scripts"))

from updater import fetch_github_latest_release, fetch_text, should_update

HERE = Path(__file__).parent
PYPROJECT = HERE / "pyproject.toml"
UV_LOCK = HERE / "uv.lock"

OWNER = "jundot"
REPO = "omlx"

BEGIN = "  # BEGIN upstream overrides\n"
END = "  # END upstream overrides\n"
SOURCE_RE = re.compile(r'(omlx = \{ git = "[^"]+", tag = )"[^"]+"')


def locked_version() -> str:
    """Return the omlx version recorded in uv.lock.

    Raises:
        ValueError: If uv.lock has no omlx package.

    """
    lock = tomllib.loads(UV_LOCK.read_text())
    for package in lock.get("package", []):
        if package.get("name") == "omlx":
            return str(package["version"])
    msg = "uv.lock has no omlx package"
    raise ValueError(msg)


def rewrite_pyproject(tag: str, overrides: list[str]) -> None:
    """Point pyproject.toml at tag and copy upstream's overrides into it.

    Args:
        tag: oMLX release tag, with its leading "v".
        overrides: upstream's [tool.uv] override-dependencies at tag.

    Raises:
        ValueError: If pyproject.toml has no omlx source line.

    """
    text = PYPROJECT.read_text()
    head, rest = text.split(BEGIN, 1)
    block, tail = rest.split(END, 1)
    # The block's leading comment is kept; only the entries are replaced.
    comment = "".join(
        line + "\n" for line in block.splitlines() if line.lstrip().startswith("#")
    )
    entries = "".join(f'  "{o}",\n' for o in overrides)
    text = head + BEGIN + comment + entries + END + tail

    text, count = SOURCE_RE.subn(rf'\1"{tag}"', text)
    if count != 1:
        msg = "no omlx source line in pyproject.toml"
        raise ValueError(msg)
    PYPROJECT.write_text(text)


def main() -> None:
    """Move packages/omlx to oMLX's latest stable release and re-lock it."""
    current = locked_version()
    # Upstream publishes .devN builds as regular (non-pre)releases.
    latest = fetch_github_latest_release(OWNER, REPO, tag_pattern=r"v\d+\.\d+\.\d+")
    print(f"Current: {current}, Latest: {latest}")

    if not should_update(current, latest):
        print("Version already up to date")
        return

    tag = f"v{latest}"
    upstream = tomllib.loads(
        fetch_text(
            f"https://raw.githubusercontent.com/{OWNER}/{REPO}/{tag}/pyproject.toml"
        )
    )
    overrides = upstream.get("tool", {}).get("uv", {}).get("override-dependencies", [])
    rewrite_pyproject(tag, overrides)

    subprocess.run(
        [
            "uv",
            "lock",
            "--upgrade",
            "--python",
            "3.13",
            "--python-preference",
            "only-system",
        ],
        cwd=HERE,
        check=True,
    )
    print(f"Updated omlx to {latest}")


if __name__ == "__main__":
    main()
