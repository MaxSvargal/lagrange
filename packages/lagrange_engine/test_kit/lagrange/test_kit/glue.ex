if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.Glue do
    @moduledoc """
    What the app supplies to the engine's test kit (`engine/FR-445`): the
    database sandbox, a tenant with its scope, and a project. The app names
    its implementation under `config :lagrange_engine, Lagrange.Engine.Test, glue:`.
    """
    @moduledoc tier: :extension

    @doc "Checks the test's database sandbox out, as `tags` ask."
    @callback sandbox(tags :: map()) :: term()

    @doc "A fresh active tenant and a scope acting in it."
    @callback tenant() :: {tenant :: map(), scope :: term()}

    @doc "A project owned by tenant `tenant_id`."
    @callback project(tenant_id :: term()) :: map()

    @doc false
    @spec impl() :: module()
    def impl,
      do:
        :lagrange_engine
        |> Lagrange.Config.get_env(Lagrange.Engine.Test, [])
        |> Keyword.get(:glue) ||
          raise(
            ArgumentError,
            "no examples product and no engine glue: name the product of the derived suites with " <>
              "config :lagrange_test_kit, product: <module>, and the engine's test glue with " <>
              "config :lagrange_engine, Lagrange.Engine.Test, glue: <module>"
          )
  end
end
