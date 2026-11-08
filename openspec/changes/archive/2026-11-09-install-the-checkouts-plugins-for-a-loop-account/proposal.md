## Why

On the dev server `mix lagrange.loop run` refused: no skill `lagrange-lane-protocol` under
`.claude/skills/` or in a plugin the project settings enable. The checkout's
`.claude/settings.json` enables `gatehouse-openspec@gatehouse`, and declares the marketplace
as a GitHub source. The loop accounts have no GitHub access and never had the marketplace,
so the plugin that carries the skill was never installed. A hand stopgap added the checkout
as a marketplace and installed the plugin as each account. The converge should do that, and
the probe should say when it has not happened.

## What Changes

- For each account and repository checkout, when the checkout holds
  `.claude-plugin/marketplace.json`, the play adds that directory as a marketplace of the
  account, and installs each plugin the checkout's `.claude/settings.json` enables from it
  (`deployment/FR-255`). When the marketplace is known at another path it is re-pointed to
  the checkout and the installed plugins are updated. A converge with nothing to change
  reports nothing changed.
- A marketplace or plugin command that fails is a `warning:`, not a failed converge.
- `mix host.probe --loop` adds a `skill:<repo>` row that fails when the loop's required
  skill `lagrange-lane-protocol` is neither under the checkout's `.claude/skills/` nor in an
  installed plugin the checkout's settings enable.

## Non-Goals

- Reaching GitHub or any remote marketplace from a loop account.
- Plugins of a marketplace the checkout does not hold.
- Uninstalling or removing a marketplace.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/tasks/repo.yml`,
  `priv/ansible/roles/loop_host/files/loop_plugins.py`, `priv/bin/probe-loop.sh`,
  `lib/lagrange_host/loop_probe.ex`, and the tests `loop_host_checkouts_test.exs` and
  `host_probe_loop_test.exs`.
- Capability: `deployment`.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host`: each checkout now runs one extra read per converge as the account.
  Cost: one python process when the checkout holds a marketplace, none otherwise.
  Escape hatch: a checkout without `.claude-plugin/marketplace.json` is untouched.
- `packages/lagrange_host/lib/lagrange_host/loop_probe.ex`: a new `skill:<repo>` row for every repository of an account.
  Cost: a host whose clone lacks the skill now reads `fail` where it read `ok`.
  Escape hatch: the next converge installs the plugin, or the checkout carries the skill under `.claude/skills/`.
