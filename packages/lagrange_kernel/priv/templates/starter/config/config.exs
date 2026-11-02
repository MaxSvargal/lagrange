import Config

config :ash, default_string_length_count: :codepoints
config :ash_oban, pro?: false

config :lagrange_kernel, product: MyApp.Product, repo: MyApp.Repo

config :lagrange_engine, Lagrange.Engine, pipelines: MyApp.Pipelines

config :my_app,
  ecto_repos: [MyApp.Repo],
  ash_domains: [MyApp.Notes]

import_config "#{config_env()}.exs"
