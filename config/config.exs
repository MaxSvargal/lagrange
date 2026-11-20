import Config

import_config "../packages/lagrange_admin_kit/config/config.exs"

config :lagrange_kernel, repo: Lagrange.Workspace.Repo

config :phoenix, :json_library, Jason
config :logger, level: :warning

# `mix pubsub.check` reports a call to these subscribe helpers outside a
# live view as it does a literal resource topic (platform/FR-120).
config :lagrange_resource, pubsub_check: [helpers: [{Lagrange.Accounts.InboxEntry, :subscribe}]]

# `mix lagrange.loop rehearse --stale` rehearses the set the workspace's
# loop.rehearsal step rejects (coding-loop/FR-389); ops builds in dev and test only.
if config_env() in [:dev, :test],
  do: config(:lagrange_loop, rehearsal_pending: {Ops.LoopRehearsal, :pending})

# A hand-back reaps the real temporary directory (testing/FR-1232); tests opt in.
if config_env() == :test, do: config(:gatehouse, reap_worktrees: false)
