import Config

config :swoosh, :api_client, Swoosh.ApiClient.Req

config :lagrange_engine, Lagrange.Engine.Roles.Model, delegated_driver: Lagrange.ModelAccess.Cli
