#!/usr/bin/env python3
"""Validate the Cloud Shell tutorial in cloudshell-tutorial.md.

Checks that it is structurally a tutorial (one H1, H2 steps), that every
file it opens exists, that every HCL block parses and is formatted, and that
every shell block is valid bash both as written and when joined by Cloud Shell's
click-to-run action. Run via `make tutorial-check`.
"""

from __future__ import annotations

import re
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
TUTORIAL = REPO / "cloudshell-tutorial.md"


def fail(message: str) -> None:
    print(f"tutorial-check: {message}", file=sys.stderr)
    sys.exit(1)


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

    blocks = re.findall(r"^```([a-z0-9]*)\n(.*?)^```$", text, re.M | re.S)

    with tempfile.TemporaryDirectory() as tmp:
        tmpdir = Path(tmp)
        hcl_count = sh_count = 0

        for index, (lang, body) in enumerate(blocks):
            if lang == "hcl":
                (tmpdir / f"block-{index:02d}.hcl").write_text(body)
                hcl_count += 1
            elif lang == "sh":
                (tmpdir / f"block-{index:02d}.sh").write_text(body)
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
            check = subprocess.run(["bash", "-n", str(script)], capture_output=True, text=True)
            if check.returncode != 0:
                fail(f"{script.name} is not valid bash:\n{check.stderr}")

            lines = script.read_text().splitlines()
            if any(line.rstrip().endswith("\\") for line in lines[:-1]):
                fail(f"{script.name} uses a line continuation that click-to-run may split")
            joined = "; ".join(lines)
            check = subprocess.run(["bash", "-n", "-c", joined], capture_output=True, text=True)
            if check.returncode != 0:
                fail(f"{script.name} is not valid when click-to-run joins lines:\n{check.stderr}")

    print(
        f"tutorial-check: OK — 1 title, {len(h2)} steps, "
        f"{len(re.findall(r'filePath=', text))} file links, "
        f"{hcl_count} hcl blocks, {sh_count} shell blocks"
    )


if __name__ == "__main__":
    main()
