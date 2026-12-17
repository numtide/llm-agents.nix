"""Tests for the pull request publisher."""

import unittest

from create_pr import needs_review

PATTERNS = ["upstream/nix/*", "!upstream/nix/sources.nix"]


class TestNeedsReview(unittest.TestCase):
    def test_listed_path_holds_the_update(self) -> None:
        changed = [
            "packages/autolith/hashes.json",
            "packages/autolith/upstream/nix/fff.nix",
        ]
        self.assertTrue(needs_review(changed, "autolith", PATTERNS))

    def test_unlisted_and_excluded_paths_pass(self) -> None:
        changed = [
            "packages/autolith/hashes.json",
            "packages/autolith/upstream/VERSION",
            "packages/autolith/upstream/nix/sources.nix",
        ]
        self.assertFalse(needs_review(changed, "autolith", PATTERNS))

    def test_patterns_only_apply_to_their_own_package(self) -> None:
        changed = ["packages/other/upstream/nix/fff.nix"]
        self.assertFalse(needs_review(changed, "autolith", PATTERNS))


if __name__ == "__main__":
    unittest.main()
