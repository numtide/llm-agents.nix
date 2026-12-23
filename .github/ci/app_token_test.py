"""Tests for minting GitHub App installation tokens."""

import base64
import io
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Any

import app_token


def b64url_decode(data: str) -> bytes:
    return base64.urlsafe_b64decode(data + "=" * (-len(data) % 4))


class TestAppToken(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        key = Path(cls.tmp.name) / "key.pem"
        subprocess.run(
            ["openssl", "genrsa", "-out", str(key), "2048"],
            check=True,
            capture_output=True,
        )
        cls.public_key = Path(cls.tmp.name) / "pub.pem"
        subprocess.run(
            ["openssl", "rsa", "-in", str(key), "-pubout", "-out", str(cls.public_key)],
            check=True,
            capture_output=True,
        )
        cls.private_key = key.read_text()

    def test_jwt_is_signed_by_the_app_key(self) -> None:
        token = app_token.app_jwt("Iv23client", self.private_key, now=1000)
        header, payload, signature = token.split(".")

        self.assertEqual(
            json.loads(b64url_decode(header)), {"alg": "RS256", "typ": "JWT"}
        )
        claims = json.loads(b64url_decode(payload))
        self.assertEqual(claims["iss"], "Iv23client")
        # GitHub rejects a JWT that is issued in its future or lives over 10 minutes.
        self.assertLess(claims["iat"], 1000)
        self.assertLessEqual(claims["exp"] - claims["iat"], 600)

        sig = Path(self.tmp.name) / "sig"
        sig.write_bytes(b64url_decode(signature))
        subprocess.run(
            [
                "openssl",
                "dgst",
                "-sha256",
                "-verify",
                str(self.public_key),
                "-signature",
                str(sig),
            ],
            input=f"{header}.{payload}".encode(),
            check=True,
            capture_output=True,
        )

    def test_token_is_limited_to_the_repository_and_permissions(self) -> None:
        requests: list[tuple[str, str, Any]] = []

        def urlopen(request: Any, timeout: float) -> io.BytesIO:  # noqa: ARG001
            body = json.loads(request.data) if request.data else None
            requests.append((request.get_method(), request.full_url, body))
            self.assertTrue(request.get_header("Authorization").startswith("Bearer "))
            if request.get_method() == "GET":
                return io.BytesIO(b'{"id": 77}')
            return io.BytesIO(b'{"token": "ghs_minted"}')

        token = app_token.installation_token(
            "Iv23client",
            self.private_key,
            "numtide/llm-agents.nix",
            {"contents": "read"},
            urlopen=urlopen,
        )

        self.assertEqual(token, "ghs_minted")
        self.assertEqual(
            requests,
            [
                (
                    "GET",
                    "https://api.github.com/repos/numtide/llm-agents.nix/installation",
                    None,
                ),
                (
                    "POST",
                    "https://api.github.com/app/installations/77/access_tokens",
                    {
                        "repositories": ["llm-agents.nix"],
                        "permissions": {"contents": "read"},
                    },
                ),
            ],
        )


if __name__ == "__main__":
    unittest.main()
