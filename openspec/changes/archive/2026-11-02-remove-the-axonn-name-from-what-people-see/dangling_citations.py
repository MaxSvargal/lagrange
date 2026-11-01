#!/usr/bin/env python3
"""Drop citations of specs that stayed with Axonn, and list each in dangling-citations.tsv.

From the repository root: `dangling_citations.py` prints the lines no rule reaches,
`--write` rewrites the files, `--table <base>` writes the list from the lines at `base`.
"""
import re
import subprocess
import sys
from pathlib import Path

ID = r"(?:design|studio|axonn-[a-z-]+)/FR-\d+(?:/S\d+)?"
ANY = re.compile(rf"(?<![\w/-]){ID}")
QUOTED = rf"`?{ID}`?(?:/S\d+)?"
LIST = rf"{QUOTED}(?:(?:,\s*|,?\s+and\s+|\s*/\s*){QUOTED})*"
DESIGN = r"(?:,|;)?\s*(?:design(?:\.md)?\s+)?D\d+(?:(?:,\s*|\s+and\s+)D\d+)*"

# Each rule keeps the sentence and removes only the reference.
RULES = [
    (re.compile(rf"(\S)[ \t]*\n([ \t]*(?:#|//)[ \t]*)\({LIST}(?:{DESIGN})?\)([.:])\s+"), r"\1\3\n\2"),
    (re.compile(rf"\s*\({LIST}(?:{DESIGN})?\)"), ""),
    (re.compile(rf"\(\s*{LIST},\s*"), "("),
    (re.compile(rf",\s*{QUOTED}(?=[,)])"), ""),
    (re.compile(rf'"{LIST}:\s+'), '"'),
    (re.compile(rf"(#|//) guards: {LIST}(?:,| --) "), r"\1 "),
    (re.compile(rf"^[ \t]*(?:#|//|\*)[ \t]*(?:guards:[ \t]*)?{LIST}\.?[ \t]*\n", re.M), ""),
    (re.compile(rf"^([ \t]*(?:#|//)[ \t]*){LIST}:\s+", re.M), r"\1"),
    (re.compile(rf"^([ \t]*(?:<%!-- )?(?:# )?){LIST}(?:{DESIGN}(?:/D\d+)?)?(?::|\.| --(?: design D\d+\.)?)\s+", re.M), r"\1"),
    (re.compile(rf"^([ \t]*// *){LIST}\)\.$", re.M), r"\1)."),
]

KEPT = [
    (r"^packages/gatehouse_openspec/", "kept: an illustrative id the parser's tests read"),
    (r"^openspec/specs/", "kept: a living spec changes when a change archives"),
    (r"/priv/repo/migrations/", "kept: a migration is history"),
    (r"/test/fixtures/", "kept: a fixture is a frozen copy that an upgrade matches by its hash"),
    (r"^packages/lagrange_test_kit_web/lib/lagrange/test_kit/journey.ex$", "kept: an example of the option in a doc"),
]


def kept(path):
    return next((why for pattern, why in KEPT if re.search(pattern, path)), None)


def cited(*tree):
    out = subprocess.run(
        ["git", "grep", "-nP", rf"(?<![\w/-]){ID}", *tree, "--", ".", ":!openspec/changes", ":!**/CHANGELOG*"],
        capture_output=True,
        text=True,
    ).stdout
    return [line.removeprefix(f"{tree[0]}:" if tree else "").split(":", 2) for line in out.splitlines()]


def rewrite(write):
    for path in sorted({row[0] for row in cited()}):
        if kept(path):
            continue
        source = Path(path).read_text()
        after = source
        for pattern, replacement in RULES:
            after = pattern.sub(replacement, after)
        if write:
            Path(path).write_text(after)
        for n, line in enumerate(after.split("\n"), 1):
            if ANY.search(line):
                print(f"{path}:{n}: {line.strip()[:170]}")


def table(base):
    rows = ["file\tline\tcitation\tdecision"]
    for path, n, line in cited(base):
        now = Path(path).read_text() if Path(path).exists() else ""
        for name in ANY.findall(line):
            why = kept(path) or ("kept: the sentence leans on the id, reworded when the file next changes" if name in now else "dropped")
            rows.append(f"{path}\t{n}\t{name}\t{why}")
    Path(__file__).with_name("dangling-citations.tsv").write_text("\n".join(rows) + "\n")
    print(f"{len(rows) - 1} citations")


if __name__ == "__main__":
    if "--table" in sys.argv:
        table(sys.argv[sys.argv.index("--table") + 1])
    else:
        rewrite("--write" in sys.argv)
