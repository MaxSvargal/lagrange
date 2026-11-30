import Config

import_config "../packages/lagrange_admin_kit/config/config.exs"

config :lagrange_kernel, repo: Lagrange.Workspace.Repo

config :phoenix, :json_library, Jason
config :logger, level: :warning

# `mix pubsub.check` reports a call to these subscribe helpers outside a
# live view as it does a literal resource topic (platform/FR-120).
config :lagrange_resource, pubsub_check: [helpers: [{Lagrange.Accounts.InboxEntry, :subscribe}]]

# A hand-back reaps the real temporary directory (testing/FR-1232); tests opt in.
if config_env() == :test, do: config(:gatehouse, reap_worktrees: false)
