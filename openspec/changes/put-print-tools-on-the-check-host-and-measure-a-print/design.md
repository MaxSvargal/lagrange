## Context

The browser libraries are installed by `browser_deps.yml`, which first sets a fact when any repository row names `assets`, then
installs `lagrange_loop_browser_packages`. That is a per-feature list; a product-specific tool (a PDF splitter, a renderer) has no
place in it. Rows already carry per-product keys such as `assets`, so a row key is the natural place.

## Decisions

- **D1. A row key, not a longer role default.** A role default would install `qpdf` on every host; the row says which products need it.
- **D2. Chromium is not duplicated.** The Playwright chromium is the one the products test against; the distribution chromium is opt-in by name in `packages:`.
- **D3. A measurement is not a gate.** It prints a figure and never records a verdict, so a slow or odd figure cannot move `green`.
- **D4. Versions in the line.** A figure without its tool versions cannot be compared across hosts (`qpdf --version`, `pdftotext -v` lines named by the row).

## Evidence

- `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:74-77`: the one browser package list, installed when a row names `assets`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/browser_deps.yml:1-25`: the install task and its warn-and-go-on refresh.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:94`, `:126-130`: the gate kinds and the refusal text.
- Lane brief of gapdrafts-1127 (2026-11-27), item I: RESHER change 15 tasks 2.4, 8.3 and 11.3. Not read: the text of RESHER change 15 (no path given in the brief).

## Risks / Trade-offs

- [A package name that does not exist on the host release fails the converge] -> the install task warns and goes on as the refresh does, and the measurement line prints `missing: NAME`.
