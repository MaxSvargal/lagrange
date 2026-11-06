import Config

if config_env() == :test do
  config :ash, default_string_length_count: :codepoints

  config :gatehouse_openspec_shop,
    ash_domains: [Gatehouse.OpenSpec.AshVerifySettingsTest.Catalog]
end
