## 1. The policy

- [ ] 1.1 Write `packages/lagrange_web_kit/test/lagrange_web/shell/content_security_policy_test.exs` for `web-shell/FR-431/S1`, `S2` and `S5` first, against a test router calling `shell_pipelines()`, `lagrange_routes()` and `lagrange_screens()`. Then add `LagrangeWeb.Plugs.ContentSecurityPolicy` with the default of design D2 and put it first in every pipeline, the names in one list the macro and the test read (D1). Verify the three scenarios; oracle: with the plug left out of `:tenant` only, S1 fails naming `:tenant`, and a plug that overwrites a set header fails S5.
- [ ] 1.2 Render the theme script from one string in `LagrangeWeb.Layouts`, cache the boot script's hash in `LagrangeWeb.Shell.Live.ClientScope`, add `LagrangeWebKit.CSP.hash/1`, and put both hashes in `script-src` (D3). Verify `web-shell/FR-431/S3`; oracle: one character added to the theme script's text in `root.html.heex` outside the hashed string fails S3, and so does `'unsafe-inline'` added to `script-src`.
- [ ] 1.3 Add `shell_pipelines(csp:)`, passed to the plug, appending per directive (D5), and the static origin when `static_url` differs from `url`. Verify `web-shell/FR-431/S4`; oracle: an implementation that replaces the directive instead of appending fails S4, which expects `'self'` kept in `script-src`.

## 2. Surface

- [ ] 2.1 Add the `CHANGELOG.md` entry (what a product adds and where, with Axonn's counter as the example), a line in `usage-rules.md` and `README.md`, and the new public names to `api.snapshot`. Verify `mix precommit` reports no surface or doc finding.

## 3. Consumers, before the release

- [ ] 3.1 (attended) Point Axonn and Reelsberry at this branch by path in scratch checkouts, run each product's browser suite and open its sign-in, settings and (Axonn) Studio pages, and record every `Refused to` console message. Write the `csp:` entries that clear Axonn's into the `CHANGELOG.md` entry of 2.1. Verify: with those entries, the same run logs no violation; Reelsberry's sign-in and account pages log none with no entry. Oracle: none, no Lagrange behaviour changes in this task.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate send-a-content-security-policy-from-the-shell --strict`.
