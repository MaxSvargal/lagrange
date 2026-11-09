## Context

Agent-read docs are the instructions an agent follows: `CLAUDE.md`,
`AGENTS.md`, `docs/agents/**`, `docs/measurements/**`, each package's
`usage-rules.md` and the shipped skills. They point at each other and at
code with relative markdown links, and a doc over its byte row is split,
which moves headings and files. Today `docs.rules` reads the rule
paragraphs, `dead_paths` reads the paths `.gatehouse.exs` names, and
`prompt_names` reads the mix tasks and paths a shipped prompt names.
None reads a markdown link, so a link to a missing file or heading passes
every gate. The 2026-11-05 sweep found `docs/METHODOLOGY.md` and
`#when-it-is-stuck` in `docs/agents/skills.md`, targets that left the
repository.

## Goals / Non-Goals

**Goals:** a broken relative link or anchor in an agent-read doc fails the
commit that causes it, whether the commit edits the doc or deletes the
target; the same check runs whole on a push.

**Non-Goals:** external links; prose naming a path without a link;
rewriting links; a markdown parser dependency.

## Decisions

**D1. A check module, `Gatehouse.DocLinks`, a built-in step
`:doc_links` in `Gatehouse.Steps`.** It follows `Gatehouse.Text`: a
`Gatehouse.Check` whose `findings/1` reads `docs: [links:]` from
`.gatehouse.exs` and returns `%Finding{rule: "doc_links", file, line,
message}`. `Gatehouse.Steps.step(:doc_links)` wraps it as `text` does
(`checks:`, `command: "gatehouse.step doc_links"`, `fix: {:edit, ...}`).
It lives in `gatehouse` because any product with agent docs has the
problem; the globs are the product's. With no `links:` key the check reads
nothing, like `text: [cyrillic: :allow]`. `Gatehouse.DeadPaths` gains the
key `[:docs, :links]`, so a glob matching no file is a finding (FR-1081).

**D2. Link extraction is a line scanner, not a markdown parser.** One
pass per doc tracks fenced blocks (a line starting with three backticks
or tildes toggles) and HTML comments, then matches inline `[t](target)`
and `![t](target)` and reference definitions `^\s*\[ref\]:\s*target` on
the remaining lines after removing inline code spans. A target with a
scheme is dropped; a title (`"..."`) and angle brackets are stripped. This
covers the forms the agent docs use today (the 2026-11-05 sweep used the
same regex). Alternative: Earmark's AST. Rejected: it adds a dependency
to `gatehouse` and resolves nothing more here.

**D3. Resolution reads the listing, not the disk.** A target resolves when
the repository's file listing (tracked or untracked but not ignored, the
`git ls-files` the other steps use) holds the path or a path under it. A
file present on disk but ignored fails: it is absent from a fresh
checkout, which is where an agent reads the doc. The listing is the one
the run shares once `scan-the-repository-once-per-gate-run` lands; until
then the check starts one `git ls-files` itself.

**D4. Anchors use GitHub's slug.** The check reads a target's headings
(`#`..`######` outside fences), slugs them (lower-case, drop punctuation
but `-` and `_`, spaces to `-`), and suffixes repeats `-1`, `-2` in
order. An explicit `<a id="...">` or `<a name="...">` also counts. A
non-markdown target is checked for existence only. Alternative: skip
anchors. Rejected: `#when-it-is-stuck` was half of the breakage, and an
anchor to a split doc is the likeliest link to break.

**D5. Where it plugs in.** `Ops.Gates.list(:precommit)` gains one step,
`doc_links`, after `docs.rules` (so a doc that is over its row or cites no
check reports first). It is not marked `paths:`, because `paths:` runs a
step whole on any matching change and cannot express "a path is gone":
the step names `scope: "doc_links"` and `Ops.DiffScope` plans it, as it
does for `shellcheck` and `gate_answers`.

| Changed paths | Plan |
|---|---|
| none a doc glob matches, none gone | `:skip` |
| docs the globs match, none gone | `{:run, [those docs]}` |
| any path that no longer exists | `{:run, []}`, every doc |

`prepush` reads `list(:prepush)`, which runs each scoped step whole;
`openspec.check` and `--all` read every doc. `mix gates.check --write`
regenerates the table in `docs/agents/gates.md`; the step's `Checks`
column and `Fix` text are written to fit.

**D6. Cost.** MEASURED 2026-11-06 on the finished step: 53 files, 235 KB.
Seven timed runs of `Gatehouse.DocLinks.findings/2` in a warm VM, 1-minute
load 40 to 95 (not under 10, so wall time is not comparable; VM CPU is the
number to read): a whole run took 178 ms of VM CPU, and a scoped run over
one changed doc 107 ms, of which the shared tracked-and-untracked listing
is all but a few ms. The whole run meets the 0.3 s target; the scoped run
misses its 0.1 s target by about 7 ms, and the miss is the listing every
scoped run needs to resolve targets, so it is accepted until the shared
listing lands. It runs in the `gatehouse` VM that already runs
`docs.rules`, so no new process starts. The figures are in
`docs/measurements/2026.md`.

## Risks / Trade-offs

- **A link meant as an example** (a template's `[text](path)`) fails. Put
  it in a code span; the check skips it (FR-1081/S2). An allowlist would
  invite the stale entry `text: [allow:]` already needs a person to prune.
- **A false positive from a slug rule** the scanner gets wrong blocks a
  commit. The fix is a `FR-1082/S2` row for the case, not a skip option.
- **`docs/agents/gates.md` is at its byte row** and gains one generated
  table row. The row is not raised: the task trims prose in the same
  commit, as `bring-the-agent-docs-under-their-ceilings` did.
- **A product's docs use `/`-rooted links** (GitHub resolves them from the
  repository root). The scanner resolves them from the root; a link the
  product's own site rewrites differently is that product's to keep out of
  the globs.
