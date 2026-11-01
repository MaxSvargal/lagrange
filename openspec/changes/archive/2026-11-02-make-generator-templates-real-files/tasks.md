## 1. Goldens

- [x] 1.1 Record each generator's output for a named product as golden files, and try a parse check over `priv/templates`; verify `platform/FR-098/S2` and `S3`; oracle: a raw parse names `repo.ex.eex`, which parses only once rendered (D4).

## 2. Move

- [x] 2.1 Move `sources.ex`'s heredocs to files, with `organizations?` and `cart?` per D2; verify `S3`.
- [x] 2.2 Move the payments installer's heredocs; verify the same way, plus `mix igniter.install` in a test project.
- [x] 2.3 Fix `repo.ex.eex`, and move eex files without branches to plain files; verify `S3` and the starter check.

## 3. Hold

- [x] 3.1 Add the template paths to formatter inputs, and add the heredoc rule; verify `platform/FR-098/S1` and `mix precommit`.
