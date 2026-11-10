## 1. Design-lane endings in the transcript (BUG-049)

- [x] 1.1 Draw `variant_ended` among the noticed harness subtypes in `Transcript.Presenter` (`web-shell/FR-442`).
- [x] 1.2 Word a complete and a stopped ending through `Panes.label/2`, falling back to the kit's words, in `Shell.Wording` (`web-shell/FR-442`).
- [x] 1.3 Give a harness event the payload's designer as part of its speaker so it folds with that designer's rows (`web-shell/FR-442`). Verified by Axonn's `transcript_plain_test.exs` (`studio/FR-377/S4`).

## 2. The addressee tag (BUG-055)

- [x] 2.1 Draw the composer's tag only when the addressee has a label, and word it "To: %{addressee}" (`web-shell/FR-443`). Verified by Axonn's composer and chip tests.
- [x] 2.2 Add the ru translations for "To: %{addressee}", "A candidate finished" and "A candidate was stopped".
