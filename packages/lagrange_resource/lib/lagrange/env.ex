defmodule Lagrange.Env do
  @moduledoc """
  The OS environment as the platform reads it (`testing/FR-049`). Compiled
  for `:test`, a variable the calling test declared with the test kit's
  `with_env/1` is read first, through `LagrangeTestKit.Env`, along the owner
  chain as `Lagrange.Config` reads a value, and one declared `nil` reads as unset;
  an empty value reads as unset (`coding-loop/FR-12292`);
  compiled for any other environment, or when the test kit is not loadable
  at the call (`testing/FR-2073`), these are `System.get_env/2` and
  `System.get_env/0`.
  """
  @moduledoc tier: :public

  use Boundary, top_level?: true, check: [in: false, out: false]

  if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Env) do
    @doc "The value of the variable `name`, or `default`."
    @spec get(String.t(), String.t() | nil) :: String.t() | nil
    def get(name, default \\ nil) when is_binary(name) do
      case if(kit?(), do: LagrangeTestKit.Env.override(name), else: :error) do
        {:ok, value} -> set(value, default)
        :unset -> default
        :error -> set(System.get_env(name), default)
      end
    end

    @doc "Every variable with a value, the declared ones over the node's, without those declared unset."
    @spec all() :: %{String.t() => String.t()}
    def all do
      overrides()
      |> Enum.reduce(System.get_env(), fn
        {name, value}, env when is_binary(value) -> Map.put(env, name, value)
        {name, _unset}, env -> Map.delete(env, name)
      end)
      |> filled()
    end

    @doc "The `env:` a child process is started with so that it sees what `get/1` reads."
    @spec child() :: [{String.t(), String.t() | nil}]
    def child do
      for {name, value} <- overrides(),
          do: {name, if(is_binary(value), do: value)}
    end

    defp overrides, do: if(kit?(), do: LagrangeTestKit.Env.overrides(), else: [])

    defp kit?, do: Code.ensure_loaded?(LagrangeTestKit.Env)
  else
    @doc "The value of the variable `name`, or `default`."
    @spec get(String.t(), String.t() | nil) :: String.t() | nil
    def get(name, default \\ nil) when is_binary(name),
      do: set(System.get_env(name), default)

    @doc "Every variable with a value."
    @spec all() :: %{String.t() => String.t()}
    def all, do: filled(System.get_env())

    @doc "The `env:` a child process is started with so that it sees what `get/1` reads."
    @spec child() :: [{String.t(), String.t() | nil}]
    def child, do: []
  end

  defp set(value, default), do: if(value in [nil, ""], do: default, else: value)

  defp filled(env), do: Map.reject(env, fn {_name, value} -> value == "" end)
end
