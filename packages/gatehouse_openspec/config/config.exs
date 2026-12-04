import Config

if config_env() == :test do
  config :ash, default_string_length_count: :codepoints
  # A hand-back reaps the real temporary directory (testing/FR-1232); tests opt in.
  config :gatehouse, reap_worktrees: false

  config :gatehouse_openspec_shop,
    ash_domains: [Gatehouse.OpenSpec.AshVerifySettingsTest.Catalog]
end
