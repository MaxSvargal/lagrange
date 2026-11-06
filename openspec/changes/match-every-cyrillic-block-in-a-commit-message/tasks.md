## 1. One class

- [ ] 1.1 Write `verification/FR-1053/S1`, `S2` and `S3` first in `test/gatehouse/cyrillic_class_test.exs`, with every non-ASCII character as a `\u{...}` escape; red until the helper matches every range. Then add the range list and the byte pattern generator to `Gatehouse.Text`, build the step's regex from the list, and write the generated pattern between marker lines in `priv/githooks/commit-msg-text`; verify S1, S2 and S3, and that `verification/FR-1040/S1` and `verification/FR-1041/S2` still pass; oracle: narrowing the helper's lead byte class back to `[\320-\323]` fails S1's U+0500 message and S2, and splitting U+A640-U+A69F as one `\352[\231-\232][\200-\277]` sequence refuses U+A6A0 in the helper only and fails S2.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate match-every-cyrillic-block-in-a-commit-message --strict`.
