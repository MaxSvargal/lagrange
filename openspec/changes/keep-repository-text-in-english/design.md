## Context

Owner decision, 2026-11-05: Lagrange's repository text is English. Russian
is spoken in the chat with the person. Products built on Lagrange (RESHER
writes its docs and commits in Russian) keep their own choice. A follow-up
from the owner the same day: Lagrange holds no Russian at all in the end,
not even translations; those leave Lagrange, and each product carries
its own (`ship-russian-translations-as-a-locale-package`, its SCR-001), and the allowlist holds
only temporary entries, each naming the change that removes it.

## Decisions

### D1. The flag: `text: [cyrillic: :forbid | :allow]`, default `:allow`

A new top-level `text:` key in `.gatehouse.exs`, so the language rules have
one home and a second script is a sibling key. The library default is
`:allow`: upgrading gatehouse changes nothing for a product that writes in
Russian. Lagrange's own `.gatehouse.exs` sets `:forbid`. The hook reads the
same key, so one switch turns the whole rule off.

### D2. A light `Gatehouse.Check` step, not a source rule

The brief suggested a `Gatehouse.SourceRules` module. The `source_rules`
step only runs when `packages/*/{lib,test}/**` and a few other paths change
(`ops/lib/gates.ex`), so a Russian line added to `docs/` or `openspec/`
would never trigger it, and widening its paths to `**` would run every
source rule on every diff. The `text` step is a `Gatehouse.Check`
(`Gatehouse.Steps.step(:text)`), with no `paths:`, so it runs on every
diff; it reads each listed file once and checks a regex
(not a heavy step). It starts
with no prerequisite (`after: []`).

### D3. What counts as Cyrillic

The Unicode blocks Cyrillic, Supplement, Extended-A, B and C
(U+0400-U+052F, U+1C80-U+1C8F, U+2DE0-U+2DFF, U+A640-U+A69F). Not
`\p{Cyrillic}`: PCRE matches it on script extensions, so the combining
acute accent U+0301 counts, which made
`packages/lagrange_kernel/test/lagrange/resource/string_length_counting_test.exs`
a false finding. The hook, in POSIX shell, matches U+0400-U+04FF by bytes
(lead byte D0-D3, then a continuation byte), which covers Russian and every
other Cyrillic language in common use.

A binary file (a NUL byte in the first 8000 bytes, git's own test, or not
valid UTF-8) is skipped. Files are those `git ls-files --cached --others
--exclude-standard` lists, through `Gatehouse.SourceRules.listed/3`, so a
new file fails before it is staged.

### D4. One finding per file, at the first line

A translation catalogue holds hundreds of lines; a finding per line would
bury the rest. The finding names the first line and the count.

### D5. The allowlist lives in `.gatehouse.exs`

`{glob, reason}` entries under `text: [allow:]`. `.gatehouse.exs` becomes
config an agent may not edit once a person lists it under `readonly:`
(`verification/FR-1003`, the `readonly` step), so no new readonly list is
needed: the allowlist rides on the same mechanism (task 4.2). An agent
cannot add that glob itself: the step reads the diff against the base, so
this change's own edit of `.gatehouse.exs` would then fail it. This change writes the first
entries; the person approving the change approves them. A blank reason and
a stale entry (covering no Cyrillic any more) are findings, so an entry
leaves as soon as the change it names lands.

### D6. The commit-msg hook calls a shipped helper

`.githooks/commit-msg` is protected from agents in this workspace, so the
check is a shipped script, `packages/gatehouse/priv/githooks/commit-msg-text`,
that a product's hook can call too, and `person/001-commit-msg.patch` makes
Lagrange's hook call it and count the subject in characters (dropping
UTF-8 continuation bytes before `wc -c`). The helper's name is no git hook
name, so a product whose `core.hooksPath` is gatehouse's `priv/githooks`
does not run it unasked. A person applies the patch (task 2.2).

### D7. Mail text goes through Gettext, one backend per package

The Russian mail in the kernel, billing and hosting senders becomes Gettext
with the English text as msgid. One backend per package
(`Lagrange.Accounts.Gettext`, `Lagrange.Billing.Gettext`,
`Lagrange.Hosting.Gettext`), because `mix gettext.extract` writes a `.pot`
only for the backends of the app it runs in; a shared kernel backend would
leave billing's and hosting's messages out of any template. Domain `mail`;
`language` holds the language names. The locale is Gettext's global one,
as `LagrangeWeb.Gettext` already uses: each sender wraps its text in
`Gettext.with_locale/2` with the recipient's locale. Mail renders byte for
byte as before in both languages (checked by capturing every mail before
and after).

`Lagrange.Accounts.Locale.label/1` reads each language's name from its own
catalogue (`pgettext("language", "Russian")` in `ru`), not a literal. Once
the `ru` catalogue moves out, a product without its own `ru` catalogue reads
"Russian".

### D8. Non-Latin test input is written as escapes

A test whose point is non-Latin input (transliteration, `filename*`
encoding, robots rules on UTF-8 paths, deliverable names) keeps its input
and writes it as `\u{...}` escapes, so the file holds no Cyrillic and the
behaviour is the same. A fixture whose text is incidental (a heading in
the template-recorder test) is translated.

## Decisions per file

The 31 files of the scan of `main` on 2026-11-05, and the files this change
added.

| File | Decision |
|---|---|
| `openspec/changes/archive/2026-10-29-declare-deliverables-with-spark/specs/agents/spec.md` | allowlisted: the archived record of `openspec/specs/agents/spec.md`, translated with it by task 4.1 |
| `openspec/changes/archive/2026-12-19-read-a-products-openspec-dialect/specs/verification/spec.md` | translated: the scenario describes the non-English rule word instead of quoting it |
| `openspec/specs/agents/spec.md` | allowlisted: read-only to agents; a person translates it (task 4.1) |
| `openspec/specs/assets/spec.md` | allowlisted: read-only to agents; a person translates it (task 4.1) |
| `packages/gatehouse/lib/gatehouse/doc_rules.ex` | translated: the `rule_words` example uses German and French words |
| `packages/gatehouse/test/gatehouse/doc_rules_test.exs` | escapes: the test is about rule words in another language |
| `packages/lagrange_billing/lib/lagrange/billing/senders/send_payment_due_email.ex` | Gettext (D7) |
| `packages/lagrange_browser/priv/template-recorder/structure.test.mjs` | translated: the heading text is incidental |
| `packages/lagrange_engine/lib/lagrange/engine/prompt/shipped/reader.progress.md` | allowlisted: its Russian example phrases move into translation data each product provides, by `ship-russian-translations-as-a-locale-package` |
| `packages/lagrange_engine/test/lagrange/deliverables_test.exs` | escapes: non-Latin product names in file names |
| `packages/lagrange_hosting/lib/lagrange/hosting/routing/label.ex` | translated: the doc says "a Cyrillic name" |
| `packages/lagrange_hosting/lib/lagrange/hosting/senders/send_environment_stopped_email.ex` | Gettext (D7) |
| `packages/lagrange_hosting/test/promoted/a_non_ascii_project_name_produces_a_readable_label_test.exs` | escapes: transliteration input |
| `packages/lagrange_hosting/test/promoted/allocation_always_yields_a_label_test.exs` | escapes: a non-Latin name among generated inputs |
| `packages/lagrange_kernel/lib/lagrange/accounts/invitation/senders/send_invitation_email.ex` | Gettext (D7); month names are `date`-context msgids, genitive in `ru` |
| `packages/lagrange_kernel/lib/lagrange/accounts/locale.ex` | Gettext: `label/1` reads the language's own catalogue (D7) |
| `packages/lagrange_kernel/lib/lagrange/accounts/mail_layout.ex` | Gettext (D7) |
| `packages/lagrange_kernel/lib/lagrange/accounts/notification/mail.ex` | Gettext (D7) |
| `packages/lagrange_kernel/lib/lagrange/accounts/notification/senders/send_member_joined_email.ex` | Gettext (D7) |
| `packages/lagrange_kernel/lib/lagrange/accounts/passkey/changes/notify_added.ex` | Gettext (D7) |
| `packages/lagrange_kernel/lib/lagrange/accounts/user/senders/send_new_user_confirmation_email.ex` | Gettext (D7) |
| `packages/lagrange_kernel/lib/lagrange/accounts/user/senders/send_password_reset_email.ex` | Gettext (D7); the subject has a `subject` context, since Russian words it differently from the title |
| `packages/lagrange_kernel/lib/lagrange/webhooks/effects/notify_endpoint_disabled.ex` | Gettext (D7) |
| `packages/lagrange_kernel/test/lagrange/accounts/mail_layout_test.exs` | escapes: asserts the Russian frame |
| `packages/lagrange_kernel/test/lagrange/accounts/password_reset_test.exs` | escapes: asserts the Russian subject |
| `packages/lagrange_site/test/robots_test.exs` | escapes: UTF-8 paths in robots rules |
| `packages/lagrange_web_kit/priv/gettext/ru/LC_MESSAGES/default.po` | allowlisted: moves out by `ship-russian-translations-as-a-locale-package` |
| `packages/lagrange_web_kit/priv/gettext/ru/LC_MESSAGES/errors.po` | allowlisted: same |
| `packages/lagrange_web_kit/priv/gettext/ru/LC_MESSAGES/studio.po` | allowlisted: same |
| `packages/lagrange_web_kit/priv/gettext/ru/LC_MESSAGES/vocabulary.po` | allowlisted: same |
| `packages/lagrange_web_kit/test/lagrange_web_kit/download_test.exs` | escapes: a non-Latin file name in `Content-Disposition` |
| `packages/{lagrange_kernel,lagrange_billing,lagrange_hosting}/priv/gettext/ru/LC_MESSAGES/*.po` (new) | allowlisted by the same `packages/*/priv/gettext/ru/LC_MESSAGES/*.po` entry: move out by `ship-russian-translations-as-a-locale-package` |

The allowlist then holds four entries, each temporary:

| Glob | Removed by |
|---|---|
| `packages/*/priv/gettext/ru/LC_MESSAGES/*.po` | `ship-russian-translations-as-a-locale-package` |
| `packages/lagrange_engine/lib/lagrange/engine/prompt/shipped/reader.progress.md` | `ship-russian-translations-as-a-locale-package` |
| `openspec/specs/{agents,assets}/spec.md` | this change, task 4.1, carried by `translate-the-agents-and-assets-specs` |
| `openspec/changes/archive/2026-10-29-declare-deliverables-with-spark/specs/agents/spec.md` | this change, task 4.1, carried by `translate-the-agents-and-assets-specs` |

## Reuse record (Principle XI)

- `Gatehouse.Check` and `Gatehouse.Steps.step({name, check})`: the step is
  built from them; no new step machinery.
- `Gatehouse.Glob`: the allowlist globs.
- `Gatehouse.SourceRules.listed/3`: the file list, cached per run and
  walked without following symlinks outside a checkout.
- `Gatehouse.Config`: one new key, validated like the others.
- `Gatehouse.SourceRules`: rejected as the host (D2).
- `docs: [forbidden:]` in `Gatehouse.DocRules` (`{glob, pattern, why}`):
  rejected; it reads only the configured docs and has no allowlist, stale
  check or switch.
- Gettext and the `LagrangeWeb.Gettext` pattern: reused for the mail (D7).
- Candidates rejected: a `git grep -P` call (depends on git's PCRE build),
  a credo check (reads only Elixir).

## Risks

- `.githooks/commit-msg` stays unpatched until a person applies the patch;
  until then the hook still counts bytes and does not refuse Cyrillic. The
  `text` step catches Cyrillic in files, not in messages.
- The `readonly` step (`verification/FR-1003`) has landed, but Lagrange's
  `.gatehouse.exs` sets no `readonly:` globs yet; until a person adds
  `.gatehouse.exs` to them, "only a person adds an entry" holds by review
  only.
