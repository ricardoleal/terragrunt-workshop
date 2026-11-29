#!/usr/bin/env python3
"""Regression tests for interactive tutorial commands."""

import importlib.util
import re
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "check_tutorial", Path(__file__).with_name("check-tutorial.py")
)
assert spec and spec.loader
check_tutorial = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check_tutorial)


class ShellBlockTests(unittest.TestCase):
    def test_cleanup_exemptions_match_tutorial_headings(self):
        headings = re.findall(r"^## (.+)$", check_tutorial.TUTORIAL.read_text(), re.M)
        cleanup_headings = {
            heading
            for heading in headings
            if re.match(r"\d+\. (?:Extra — )?clean\b", heading, re.I)
        }
        self.assertEqual(cleanup_headings, check_tutorial.CLEANUP_HEADINGS)

    def test_interactive_commands_and_pipelines_are_allowed(self):
        for command in (
            'cd "$(git rev-parse --show-toplevel)/dev/vpc"',
            'cd "$(git rev-parse --show-toplevel)/dev/vpc" && terragrunt apply',
            "terragrunt apply",
            "terragrunt destroy",
            "terragrunt run --all -- plan",
            """terragrunt output values | sed '/"api_token" =/d; /"db_password" =/d'""",
        ):
            with self.subTest(command=command):
                self.assertIsNone(check_tutorial.shell_block_problem(command))

    def test_noninteractive_or_chained_commands_are_rejected(self):
        for command in (
            "cd dev\nterragrunt apply",
            "cd dev && terragrunt apply && terragrunt output",
            "terragrunt apply && terragrunt output",
            "terragrunt apply -auto-approve",
            "terragrunt apply --auto-approve=true",
            "terragrunt run --non-interactive -- plan",
            "terragrunt render --working-dir vpc",
            "terragrunt run --all -- apply",
            "terragrunt stack run -- destroy",
        ):
            with self.subTest(command=command):
                self.assertIsNotNone(check_tutorial.shell_block_problem(command))


if __name__ == "__main__":
    unittest.main()
