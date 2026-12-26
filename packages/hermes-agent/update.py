"""Update Hermes Agent and its vendored nemo-relay and browser-harness.

Both follow the agent's pyproject constraints, which upstream raises
regularly: nemo-relay moves to the newest upstream tag that satisfies its
range, and browser-harness to the exact version that the agent pins.
"""

import re
import subprocess
import sys
import tomllib
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).parent.parent.parent / "scripts"))

from updater import (
    fetch_github_latest_release,
    fetch_json,
    fetch_text,
    should_update,
)
from updater.nix import nix_eval
from updater.version import compare_versions

OWNER = "NousResearch"
REPO = "hermes-agent"
NEMO_RELAY_OWNER = "NVIDIA"
NEMO_RELAY_REPO = "NeMo-Relay"
STABLE_VERSION_RE = re.compile(r"[0-9]+\.[0-9]+\.[0-9]+")
# Calendar tags (v2026.M.D) outrank semver, so require a short major.
AGENT_TAG_RE = r"v\d{1,3}\.\d+\.\d+"
PACKAGE_NIX = Path(__file__).parent / "unwrapped.nix"


NEMO_RELAY_REQ_RE = re.compile(r"nemo-relay\s*([<>=!,.\d\s]+)")
# Only a single exact pin matches, so anything else stops the update.
BROWSER_HARNESS_PIN_RE = re.compile(r"browser-harness\s*==\s*([\w.]+)\s*(?:;|$)")
SPEC_RE = re.compile(r"(>=|<=|==|<|>)\s*([\d.]+)")
SPEC_OPS = {
    ">=": lambda c: c >= 0,
    "<=": lambda c: c <= 0,
    "==": lambda c: c == 0,
    ">": lambda c: c > 0,
    "<": lambda c: c < 0,
}


def match_core_dependency(agent_version: str, pattern: re.Pattern[str]) -> str:
    """Return what ``pattern`` captures from the agent's core dependencies."""
    url = (
        f"https://raw.githubusercontent.com/{OWNER}/{REPO}/"
        f"v{agent_version}/pyproject.toml"
    )
    pyproject = tomllib.loads(fetch_text(url))
    for dep in pyproject["project"]["dependencies"]:
        m = pattern.match(dep)
        if m:
            return m.group(1)
    msg = (
        f"v{agent_version} pyproject.toml has no core dependency "
        f"matching {pattern.pattern}"
    )
    raise ValueError(msg)


def satisfies(version: str, spec: list[tuple[str, str]]) -> bool:
    """Check a version against simple comparison constraints."""
    return all(SPEC_OPS[op](compare_versions(version, bound)) for op, bound in spec)


def resolve_nemo_relay_version(spec: list[tuple[str, str]]) -> str:
    """Pick the newest stable NeMo-Relay tag satisfying ``spec``."""
    tags: Any = fetch_json(
        f"https://api.github.com/repos/{NEMO_RELAY_OWNER}/{NEMO_RELAY_REPO}"
        "/tags?per_page=100"
    )
    candidates: list[str] = [
        t["name"]
        for t in tags
        if STABLE_VERSION_RE.fullmatch(t["name"]) and satisfies(t["name"], spec)
    ]
    if not candidates:
        msg = f"no {NEMO_RELAY_REPO} tag satisfies {spec}"
        raise ValueError(msg)
    best = candidates[0]
    for c in candidates[1:]:
        if compare_versions(c, best) > 0:
            best = c
    return best


def update_nemo_relay(agent_version: str) -> None:
    """Bump the vendored nemo-relay if the agent's constraint demands it."""
    spec = SPEC_RE.findall(match_core_dependency(agent_version, NEMO_RELAY_REQ_RE))
    current = nix_eval(".#hermes-agent.nemo-relay.version")
    target = resolve_nemo_relay_version(spec)
    print(f"nemo-relay: current {current}, target {target} {spec}")
    if not should_update(current, target):
        return
    subprocess.run(
        ["nix-update", "--flake", "hermes-agent.nemo-relay", "--version", target],
        check=True,
    )


def update_browser_harness(agent_version: str) -> None:
    """Move the vendored browser-harness to the version the agent pins."""
    target = match_core_dependency(agent_version, BROWSER_HARNESS_PIN_RE)
    current = nix_eval(".#hermes-agent.browser-harness.version")
    print(f"browser-harness: current {current}, target {target}")
    if current == target:
        return
    subprocess.run(
        ["nix-update", "--flake", "hermes-agent.browser-harness", "--version", target],
        check=True,
    )


def update_rev(agent_version: str) -> None:
    """Pin the commit of the release tag, which nix-update does not touch."""
    commit: Any = fetch_json(
        f"https://api.github.com/repos/{OWNER}/{REPO}/commits/v{agent_version}"
    )
    text, count = re.subn(
        r'^(  rev = ")[0-9a-f]{40}',
        rf"\g<1>{commit['sha']}",
        PACKAGE_NIX.read_text(),
        flags=re.MULTILINE,
    )
    if count != 1:
        sys.exit(f"expected one rev in {PACKAGE_NIX}, found {count}")
    PACKAGE_NIX.write_text(text)


def main() -> None:
    """Update the agent to the latest stable release."""
    current = nix_eval(".#hermes-agent.version")
    latest = fetch_github_latest_release(OWNER, REPO, tag_pattern=AGENT_TAG_RE)
    print(f"Current: {current}, Latest stable: {latest}")

    if should_update(current, latest):
        subprocess.run(
            [
                "nix-update",
                "--flake",
                "hermes-agent",
                "--version",
                latest,
                "--subpackage",
                "hermes-frontend",
                "--override-filename",
                str(PACKAGE_NIX),
            ],
            check=True,
        )
        current = latest
        update_rev(current)

    update_nemo_relay(current)
    update_browser_harness(current)


if __name__ == "__main__":
    main()
