# SPDX-FileCopyrightText: 2025 OmniNode.ai Inc.
# SPDX-License-Identifier: MIT
"""OMN-21284 AC2: no sync script or registry list names a retired repository.

Read: ``repos.yaml`` (the registry list), ``install.sh``, ``Makefile`` and every
file under ``scripts/``. Whole-line comments are skipped. Stdlib only, so the
pre-commit hook runs this file directly:

    python3 tests/test_retired_repositories.py
"""

import re
import sys
from pathlib import Path

RETIRED = ("omnibase_compat", "onex_change_control")
ROOT = Path(__file__).resolve().parents[1]

# A retired name as a whole token: a longer name that contains it is another name.
RETIRED_TOKEN = re.compile(
    r"(?<![A-Za-z0-9_.-])("
    + "|".join(re.escape(name) for name in RETIRED)
    + r")(?![A-Za-z0-9_-])"
)


def retired_repositories_named(root: Path) -> list[str]:
    """Return ``<path>: <name>`` for each retired name a read file holds."""
    candidates = [root / "repos.yaml", root / "install.sh", root / "Makefile"]
    candidates += (root / "scripts").rglob("*")
    offenders: set[str] = set()
    for path in candidates:
        if not path.is_file():
            continue
        for line in path.read_text(encoding="utf-8", errors="ignore").splitlines():
            if line.lstrip().startswith("#"):
                continue
            for name in RETIRED_TOKEN.findall(line):
                offenders.add(f"{path.relative_to(root)}: {name}")
    return sorted(offenders)


def _write(root: Path, files: dict[str, str]) -> None:
    for relative, text in files.items():
        (root / relative).parent.mkdir(parents=True, exist_ok=True)
        (root / relative).write_text(text, encoding="utf-8")


def test_a_retired_repository_in_a_sync_script_or_registry_list_is_refused(
    tmp_path: Path,
) -> None:
    _write(
        tmp_path,
        {
            "repos.yaml": "repositories:\n  - name: onex_change_control\n",
            "install.sh": "clone OmniNode-ai/onex_change_control\n",
            "Makefile": "\tfor r in omnibase_compat; do :; done\n",
            "scripts/nested/sync.sh": "for r in onex_change_control; do :; done\n",
        },
    )
    assert retired_repositories_named(tmp_path) == [
        "Makefile: omnibase_compat",
        "install.sh: onex_change_control",
        "repos.yaml: onex_change_control",
        "scripts/nested/sync.sh: onex_change_control",
    ]


def test_comments_and_longer_names_are_not_refused(tmp_path: Path) -> None:
    _write(
        tmp_path,
        {
            "scripts/sync.sh": "# onex_change_control was retired\n"
            "clone onex_change_control_notes\n"
            "clone my.omnibase_compat\n",
        },
    )
    assert retired_repositories_named(tmp_path) == []


def test_this_repository_names_no_retired_repository() -> None:
    assert retired_repositories_named(ROOT) == []


if __name__ == "__main__":
    found = retired_repositories_named(ROOT)
    for offender in found:
        print(f"retired repository named: {offender}")
    sys.exit(1 if found else 0)
