import Config
import_config Path.join(Mix.Project.deps_paths()[:lagrange_kernel], "priv/config/dotenv.exs")

config :ash, default_string_length_count: :codepoints
config :ash_oban, pro?: false

config :lagrange_kernel, product: MyApp.Product, repo: MyApp.Repo

config :my_app,
  ecto_repos: [MyApp.Repo],
  ash_domains: [MyApp.Notes]

import_config "#{config_env()}.exs"
