#!/usr/bin/env python3
"""Validate the Cloud Shell tutorial in cloudshell-tutorial.md.

Checks that it is structurally a tutorial (one H1, H2 steps), that every
file it opens exists, that every HCL block parses and is formatted, and that
workshop shell blocks keep commands together by directory and use interactive
Terragrunt applies. Cleanup blocks may use automated commands.
Run via `make tutorial-check`.
"""

from __future__ import annotations

import re
import shlex
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
TUTORIAL = REPO / "cloudshell-tutorial.md"
CLEANUP_HEADINGS = {
    "12. Clean up (2 min)",
    "18. Clean up part 3 (10 min)",
    "21. Extra — clean generated stacks (2 min)",
}


def fail(message: str) -> None:
    print(f"tutorial-check: {message}", file=sys.stderr)
    sys.exit(1)


def shell_block_problem(body: str) -> str | None:
    lines = body.strip().splitlines()
    if len(lines) != 1:
        return "must contain exactly one command line"

    lexer = shlex.shlex(lines[0], posix=True, punctuation_chars=";&|")
    lexer.whitespace_split = True
    lexer.commenters = ""
    try:
        tokens = list(lexer)
    except ValueError as exc:
        return f"invalid shell quoting: {exc}"

    operators = [token for token in tokens if token in {";", "&&", "||", "&"}]
    if operators and not (
        operators == ["&&"]
        and len(tokens) >= 4
        and tokens[0] == "cd"
        and tokens[2] == "&&"
    ):
        return "must not chain commands"
    if any(
        token.startswith(("-auto-approve", "--auto-approve", "--non-interactive", "--working-dir"))
        for token in tokens
    ):
        return "must use interactive commands from the working directory"
    if "terragrunt" in tokens and ({"apply", "destroy"} & set(tokens)):
        if "--all" in tokens or ("stack" in tokens and "run" in tokens):
            return "must apply or destroy units individually"
    return None


def main() -> None:
    if not TUTORIAL.exists():
        fail(f"missing {TUTORIAL}")

    text = TUTORIAL.read_text()

    h1 = re.findall(r"^# (.+)$", text, re.M)
    h2 = re.findall(r"^## (.+)$", text, re.M)
    if len(h1) != 1:
        fail(f"expected exactly one H1, found {len(h1)}")
    if len(h2) < 2:
        fail(f"expected multiple H2 steps, found {len(h2)}")

    # Directives must be balanced.
    for name in sorted({m.lstrip("/") for m in re.findall(r"<(/?walkthrough-[a-z-]+)", text)}):
        opens = len(re.findall(rf"<{name}[ >]", text))
        closes = text.count(f"</{name}>")
        if opens != closes:
            fail(f"{name}: {opens} opening tags, {closes} closing tags")

    # Every chapter the panel links to must exist.
    for rel in re.findall(r'filePath="([^"]+)"', text):
        if not (REPO / rel).exists():
            fail(f"filePath does not exist: {rel}")

    blocks = re.finditer(r"^```([a-z0-9]*)\n(.*?)^```$", text, re.M | re.S)
    headings = list(re.finditer(r"^## (.+)$", text, re.M))

    with tempfile.TemporaryDirectory() as tmp:
        tmpdir = Path(tmp)
        hcl_count = sh_count = 0
        cleanup_scripts: set[Path] = set()

        for index, block in enumerate(blocks):
            lang, body = block.groups()
            if lang == "hcl":
                (tmpdir / f"block-{index:02d}.hcl").write_text(body)
                hcl_count += 1
            elif lang == "sh":
                script = tmpdir / f"block-{index:02d}.sh"
                script.write_text(body)
                preceding = [heading for heading in headings if heading.start() < block.start()]
                if preceding and preceding[-1].group(1) in CLEANUP_HEADINGS:
                    cleanup_scripts.add(script)
                sh_count += 1

        if hcl_count == 0:
            fail("no hcl blocks found")

        fmt = subprocess.run(
            ["terragrunt", "hcl", "fmt", "--check", str(tmpdir)],
            capture_output=True,
            text=True,
        )
        if fmt.returncode != 0:
            fail("HCL snippets are not valid/formatted:\n" + fmt.stdout + fmt.stderr)

        for script in sorted(tmpdir.glob("*.sh")):
            if script not in cleanup_scripts:
                problem = shell_block_problem(script.read_text())
                if problem:
                    fail(f"{script.name}: {problem}")
            check = subprocess.run(["bash", "-n", str(script)], capture_output=True, text=True)
            if check.returncode != 0:
                fail(f"{script.name} is not valid bash:\n{check.stderr}")

    print(
        f"tutorial-check: OK — 1 title, {len(h2)} steps, "
        f"{len(re.findall(r'filePath=', text))} file links, "
        f"{hcl_count} hcl blocks, {sh_count} shell blocks"
    )


if __name__ == "__main__":
    main()
