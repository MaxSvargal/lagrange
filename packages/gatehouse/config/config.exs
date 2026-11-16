import Config

if config_env() == :test do
  config :ash, default_string_length_count: :codepoints
  config :gatehouse, overrides: [docker_free_bytes: {:ok, 1_000_000_000_000}]
  # A hand-back reaps the real temporary directory (testing/FR-1232); tests opt in.
  config :gatehouse, reap_worktrees: false
  config :gatehouse_shop, ash_domains: [Shop.Orders, Shop.Shared]
  config :gatehouse_shop_extra, ash_domains: [Shop.Extra]
  config :gatehouse_mail, ash_domains: [Mail.Sent, Shop.Shared]
end
