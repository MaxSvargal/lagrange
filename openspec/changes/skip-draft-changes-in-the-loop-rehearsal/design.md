## Decisions

- D1: the status is read from `.openspec.yaml` with
  `Gatehouse.OpenSpec.Metadata.parse/1` and `text/2`, the reader the change
  status gate uses. A missing or unreadable file reads as not a draft, so
  the step keeps judging the change.
- D2: only the directory-touch path is filtered. Names that come from the
  `Change:` trailers of the range are kept, so a commit that touches loop
  accounting files and names a draft still needs its rehearsal.
