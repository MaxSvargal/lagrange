## 1. The inbox resource

- [x] 1.1 Write `accounts/FR-087/S1` to `S3` first in `packages/lagrange_kernel/test/lagrange/accounts/inbox_entry_test.exs`; red while no resource exists. Then add `Lagrange.Accounts.InboxEntry` with tenant by attribute, the `keep` upsert on `one_entry_per_case` that clears `read_at`, and its migration (D1). Verify the three scenarios. Oracle: an upsert that keeps `read_at` fails S2's unread check; an identity without `subject` merges two subjects' entries and fails S2's count with a second subject. {tokens: 40000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/accounts/inbox_entry_test.exs` (FR-087/S1 to S3 green). S3 runs with the fixture product, which declares no `:in_app`: an enabled `:in_app` answer still mails and writes no entry.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/inbox_entry.ex -- `:read_at` dropped from `keep`'s `upsert_fields`, so an update keeps the old read time
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/inbox_entry_test.exs:70 -- "the same case updates its entry and marks it unread"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/inbox_entry.ex -- `one_entry_per_case` without `:subject`
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/inbox_entry_test.exs:57 -- "the same case updates its entry and marks it unread" (the upsert names no unique index the migration made and fails)
- [x] 1.2 Write `accounts/FR-088/S1` to `S3` first in `test/lagrange/accounts/inbox_reads_test.exs`; then add `inbox` (keyset, newest first), `mark_read`, `mark_all_read`, `unread_count` with the actor policy and code interfaces on `Lagrange.Accounts` (D2). Verify the three scenarios. Oracle: a policy that checks membership instead of `user_id == actor(:id)` lets B read A's entry and fails S2; a count that skips the tenant fails S3. {tokens: 40000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/accounts/inbox_reads_test.exs test/lagrange/accounts/inbox_entry_test.exs` (FR-088/S1 to S3 and FR-087 green). Every call runs under the scope `Binding.bind/2` gives, and the read and update policy also forbids a row outside the scope's `tenant_id`, which is the form `tenant_isolation` recognises; `inbox_entries` gets its list and unread indexes.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/inbox_entry.ex -- the read and update policy authorizes `ActorIsScopeMember` instead of `user_id == actor(:id)`
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/inbox_reads_test.exs:63 -- "another person's entry is out of reach"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/inbox_entry/unread_count.ex -- the count drops the tenant
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/inbox_reads_test.exs:87 -- "another organization's entries stay there"

## 2. The channel and the topic

- [x] 2.1 Add the optional `address/1` callback to `Lagrange.Accounts.Notification.Channel`, answer it in a new `Lagrange.Accounts.Notification.InApp` adapter, make `Notification.channels/4` use it before the `MessengerLink` lookup, and forward `[:action, :recipient, :case, :title]` from `Channel.deliver/3` (D3). Verify `accounts/FR-087/S3` and the existing tests under `test/lagrange/accounts/notification*`. Oracle: a `channels/4` that still requires a `MessengerLink` drops `:in_app` and fails `FR-087/S1`. {tokens: 35000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/accounts/inbox_channel_test.exs test/lagrange/accounts/inbox_entry_test.exs test/lagrange/accounts/notification_preference_test.exs test/lagrange/accounts/notify_on_membership_test.exs test/lagrange/accounts/preference_channel_migration_test.exs test/promoted/refine_the_platform_and_framework/notification_action_test.exs` (FR-087/S1 through the port with a product that declares `:in_app`, FR-087/S3, and the existing notification tests green). `text:` is forwarded too, as the entry's body.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/notification.ex -- `channels/4` takes every address from the `MessengerLink`s, as before
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/inbox_channel_test.exs:61 -- "a declared in-app channel keeps the notification with no linked address"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/notification/channel.ex -- the port forwards only `:action` to the adapter
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/inbox_channel_test.exs:85 -- "a declared in-app channel keeps the notification with no linked address"
- [x] 2.2 Write `accounts/FR-089/S1` and `S2` first in `test/lagrange/accounts/inbox_topic_test.exs`; then broadcast `{:inbox, ...}` in `after_transaction` on `InboxEntry.topic/2`, and register the subscribe helper under `:pubsub_check` (D4). Verify both scenarios and `platform/FR-120`'s check. Oracle: a broadcast in `after_action` fires inside a rolled-back transaction and fails S2. {tokens: 25000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/accounts/inbox_topic_test.exs test/lagrange/accounts/inbox_reads_test.exs test/lagrange/accounts/inbox_entry_test.exs test/lagrange/accounts/inbox_channel_test.exs` (FR-089/S1 and S2 green), and at the root `mix pubsub.check packages/*/lib` (none new); a probe source whose plain module calls `InboxEntry.subscribe/2` is reported by `Lagrange.Resource.PubSub.Check.scan/2` under the root config. `mark_read` is not atomic, so its broadcast runs after the transaction; `mark_all_read` marks quietly and tells the count once.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/inbox_entry/broadcast.ex -- the broadcast runs in `after_action` instead of `after_transaction`
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/inbox_topic_test.exs:74 -- "a rolled-back write is silent"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/inbox_entry/mark_all_read.ex -- the bulk marks are not quiet, so each tells its own count
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/inbox_topic_test.exs:58 -- "a new entry reaches a live view"

## 3. Sender, readers and the effect

- [x] 3.1 Write `accounts/FR-090/S1` and `S2` first in `test/lagrange/accounts/notification_readers_test.exs`; then add the `Lagrange.Accounts.Notification.Sender` behaviour and `Notification.notify/5`, which calls `readers/3` once and drops every channel for a recipient it leaves out (D5). Verify both scenarios. Oracle: calling `readers/3` per recipient fails S1's single-call assertion; treating `{:error, _}` as "everyone" fails S2. {tokens: 40000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/accounts/notification_readers_test.exs test/lagrange/accounts/inbox_channel_test.exs test/lagrange/accounts/notify_on_membership_test.exs test/lagrange/accounts/notification_preference_test.exs` (FR-090/S1 and S2 green, the existing notification tests unchanged). `render/2`'s action is the port's `Channel.action()`, a label and a path, not the design sketch's url, since the mail and Telegram adapters take a path. `api.snapshot` gains the inbox, in-app and sender surface of 1.1 to 3.1.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/notification.ex -- `readers/3` is asked once per recipient
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/notification_readers_test.exs:90 -- "a recipient the sender's answer leaves out gets neither the mail nor the entry"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/notification.ex -- a failed readability answer tells every recipient
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/notification_readers_test.exs:113 -- "a failing answer tells nobody and logs the subject and the failure"
- [ ] 3.2 Write `accounts/FR-091/S1` to `S3` first in `test/lagrange/accounts/notify_effect_test.exs` with a fixture product module and resource; then add `Lagrange.Accounts.Notification.Notify` implementing `Lagrange.Resource.Effect` (D6). Verify the three scenarios and `test/lagrange/accounts/workers/notify_membership_worker_test.exs` unchanged. Oracle: a `Notify` that enqueues an Oban job directly instead of through the outbox delivers after a rollback and fails S2; a `notify/5` that skips `Locale.put/1` renders in the default language and fails S1. {tokens: 45000}

## 4. Retention and docs

- [ ] 4.1 Add the `:prune` destroy for read entries older than `notification_inbox_retention_days` (default 180) and its AshOban trigger, following `platform/FR-026`; test it in `inbox_entry_test.exs`. Verify the prune test. Oracle: a prune that ignores `read_at` deletes unread entries and fails the test's unread row. {tokens: 20000}
- [ ] 4.2 Write the usage guide `packages/lagrange_kernel/usage-rules/accounts.md` section "In-app inbox": declaring `channel :in_app`, a `Sender` with `render/2` and `readers/3`, the `effects` line with `Notify`, subscribing to the topic from a live view, what the product writes versus gets, and the extension points; add the `CHANGELOG.md` entry. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 12000}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-in-app-notifications-in-an-inbox --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
