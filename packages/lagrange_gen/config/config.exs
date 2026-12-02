import Config

if config_env() == :test do
  config :lagrange_app, test_kit: true
  config :ash, default_string_length_count: :codepoints
  config :ash, validate_domain_config_inclusion?: false
end
