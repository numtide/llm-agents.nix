#!/usr/bin/env python3
"""Print a GitHub App installation token for one repository.

Usage: app_token.py OWNER/REPO PERMISSION=LEVEL...

Environment variables:
  APP_CLIENT_ID: client ID of the GitHub App (required)
  APP_PRIVATE_KEY: PEM private key of the GitHub App (required)
"""

import argparse
import base64
import json
import os
import subprocess
import tempfile
import time
import urllib.request
from collections.abc import Callable
from pathlib import Path
from typing import Any

API = "https://api.github.com"


def b64url(data: bytes) -> str:
    """Encode as JWTs want it: base64url without padding."""
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def app_jwt(client_id: str, private_key: str, now: int) -> str:
    """Sign a JWT that authenticates as the App itself."""
    header = {"alg": "RS256", "typ": "JWT"}
    # Backdated because GitHub rejects a JWT issued ahead of its own clock.
    claims = {"iss": client_id, "iat": now - 60, "exp": now + 300}
    signed = ".".join(
        b64url(json.dumps(part, separators=(",", ":")).encode())
        for part in (header, claims)
    )
    with tempfile.TemporaryDirectory() as tmp:
        key = Path(tmp) / "key.pem"
        key.touch(mode=0o600)
        key.write_text(private_key)
        signature = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", str(key)],
            input=signed.encode(),
            check=True,
            capture_output=True,
        ).stdout
    return f"{signed}.{b64url(signature)}"


def installation_token(
    client_id: str,
    private_key: str,
    repository: str,
    permissions: dict[str, str],
    urlopen: Callable[..., Any] = urllib.request.urlopen,
) -> str:
    """Mint a token for `repository` alone that holds only `permissions`."""
    jwt = app_jwt(client_id, private_key, int(time.time()))

    def api(path: str, body: dict[str, Any] | None = None) -> dict[str, Any]:
        request = urllib.request.Request(
            f"{API}{path}",
            data=None if body is None else json.dumps(body).encode(),
            headers={
                "Authorization": f"Bearer {jwt}",
                "Accept": "application/vnd.github+json",
            },
        )
        with urlopen(request, timeout=30) as response:
            return json.loads(response.read())

    installation = api(f"/repos/{repository}/installation")["id"]
    return api(
        f"/app/installations/{installation}/access_tokens",
        {"repositories": [repository.split("/")[1]], "permissions": permissions},
    )["token"]


def main() -> None:
    """Print the token for the repository and permissions on the command line."""
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("repository", help="OWNER/REPO the token is limited to")
    parser.add_argument(
        "permissions", nargs="+", metavar="PERMISSION=LEVEL", help="e.g. contents=write"
    )
    args = parser.parse_args()
    print(
        installation_token(
            os.environ["APP_CLIENT_ID"],
            os.environ["APP_PRIVATE_KEY"],
            args.repository,
            dict(p.split("=", 1) for p in args.permissions),
        )
    )


if __name__ == "__main__":
    main()
