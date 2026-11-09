import Config

if config_env() == :test do
  config :ash, default_string_length_count: :codepoints
  config :gatehouse, overrides: [docker_free_bytes: {:ok, 1_000_000_000_000}]
  config :gatehouse_shop, ash_domains: [Shop.Orders, Shop.Shared]
  config :gatehouse_shop_extra, ash_domains: [Shop.Extra]
  config :gatehouse_mail, ash_domains: [Mail.Sent, Shop.Shared]
end
