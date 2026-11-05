## Context

See proposal.md, Why. Existing parts are `mix gatehouse.mutate --base REF` (mutates the clauses a diff touches), `mix gatehouse.affected --since REF --explain`, `Gatehouse.Graph.References`, `api.snapshot`, `mix gatehouse.brief`, and the ledger at `.git/gatehouse/ledger.tsv`. `mix openspec.ash.verify` reports scope creep as exit 2 and moves to `gatehouse_openspec` in `keep-one-copy-of-the-tooling`.

Measured on Lagrange at `2c388bc2`, with 2,714 commits, one script and no code changed. The subject-line match for a fix found 121 non-merge commits. Of those, 16 touch at most five `lib` files and also a test, 35 touch `lib` with no test, and 23 touch gate code. Only one subject starts with Revert. The ledger's outcomes predate `stop-the-gates-reporting-green`, so its counts are a rough signal.

## Goals / Non-Goals

**Goals:** a reviewer starts from evidence rather than from the raw diff, and every part of the reviewer can be measured.

**Non-Goals:** replacing a human reviewer. A gate's verdict stays separate from a review's opinion.

## Decisions

### D1. One finding shape

```elixir
%Gatehouse.Review.Finding{source: :blast | :mutant | :affected | :scope | :judge,
                          rule: String.t(), file: Path.t(), line: pos_integer(),
                          claim: String.t(), failure: String.t(), fix: String.t() | nil}
```

A source is a function from a diff to `{:ok, [finding]}` or `{:not_run, reason}`. The second value is what stops the false green this set began with. A rejected alternative is sources printing their own text, since that gives no yield data and no benchmark. Output is Markdown or JSON.

### D2. Comments and blocks stay apart

The report always exits 0 unless the task itself breaks. A finding that deserves to block graduates to a rule in `precommit`, with its yield as the evidence. Rejected: a severity that blocks in the report, which would give two places that can fail a push.

### D3. Yield uses a fingerprint

The fingerprint is rule, file and the clause or normalized line text, so a moved line keeps it. Rows append to `.git/gatehouse/review.tsv` beside the ledger. A finding gone from a later run on the same branch counts as acted on, which overcounts when code is deleted for another reason. That bias is accepted and stated in the listing. Runs are local, so the file lives as long as the clone. A remote runner that does not keep `.git/gatehouse/` is out of scope until one exists.

### D4. The benchmark uses this repo's fixes

A corpus row names a fix commit and the file and line range a reviewer should flag. The benchmark checks out the fix's parent with the fix's tests applied and runs the review with the fix's diff reversed. The 16 small fix commits are the first candidates, read by hand, since subject lines over-match and some will not qualify. Clean commits come from a sample with no later fix touching those lines. Corpus size is small on purpose, and the output states its count. Rejected: seeded synthetic bugs, which measure the seeding.

### D5. Change coupling is out

I proposed coupling as a first source and then measured it. Over the last 1,500 commits, pairs changing together at least 6 times with 70% confidence numbered 8 of them in 2,127 files, and one was a lib and test twin. Trained on all but the newest 200 commits, 5 rules remained. On those 200 commits both sides changed 2 times and one side only 27 times, flagging 14 commits. Package renames from `axonn_` split the history, which depresses the count, and following renames could help. It is still too noisy to start with. Churn hotspots are out for the same lack of evidence. If a later benchmark shows misses that coupling would catch, it can come back as a source.

### D6. A judge is a command

`.gatehouse.exs` may name `review: [judge: {cmd, env: [...]}]`. The command takes the report's JSON on stdin and returns findings as JSON. Gatehouse cannot depend on `lagrange_model_access`, and a command keeps the vendor out of it. The diff is untrusted input, so the process gets an allowlisted environment, and any write-capable tools are the command's own concern and documented as not to be given. The judge lands only after the benchmark has a baseline, since an unmeasured judge can only be argued about. A second pass that tries to refute each finding belongs inside the command.

### D7. Enforcement

| Rule | Mechanism |
|---|---|
| A finding names its failure | Struct enforces keys, and an empty `failure` is a task error |
| A missing source is visible | `{:not_run, reason}` is the only other return |
| Reviewer quality holds | Benchmark step, reporting `warned` by `FR-909` |
| Rules earn their place | Yield listing by `FR-908`, acted on in review |

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Mutation` and `gatehouse.mutate --base` | Adopted for mutants. |
| `Gatehouse.Tests.Lanes.affected` | Adopted for affected tests. |
| `Gatehouse.Graph.References`, `Gatehouse.Api` | Adopted for blast radius. |
| `mix openspec.ash.verify` | Adopted for scope. |
| Ledger format and `attempt/2` outcomes | Adopted as the model for yield rows and `warned`. |
| `mix gatehouse.brief` | Adopted as context for a judge. |
| Claude Code's `code-review` skill | Considered as the judge, and left as one possible command. |

## Risks / Trade-offs

- [Mutants take too long] → A budget, 10 minutes by default, and `FR-907/S2` lists the rest as unchecked.
- [The report becomes a comment nobody reads] → Yield shows that within weeks, and the listing removes noisy rules.
- [The corpus is small, so numbers mislead] → It prints its size, and the numbers guide work without gating a push.
- [Prompt injection through a diff] → Allowlisted environment, comment-only output, and dropped citations.
- [Research figures from memory shaped the fix-rate approach] → Facebook's and Google's published numbers are unchecked here. The yield listing measures this repo instead.

## Migration Plan

Additive. Each source lands alone and is usable alone. Rollback is not running the task.

## Open Questions

- Where yield rows live if a remote runner is added later. Today they stay in `.git/gatehouse/review.tsv`, and a remote runner would need a data branch or an artifact store.
