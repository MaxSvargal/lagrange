defmodule Lagrange.Env do
  @moduledoc """
  The OS environment as the platform reads it (`testing/FR-049`). Compiled
  for `:test`, a variable the calling test declared with the test kit's
  `with_env/1` is read first, through `LagrangeTestKit.Env`, along the owner
  chain as `Lagrange.Config` reads a value, and one declared `nil` reads as unset;
  compiled for any other environment, these are `System.get_env/2` and
  `System.get_env/0`.
  """

  use Boundary, top_level?: true, check: [in: false, out: false]

  require Logger

  if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Env) do
    @doc "The value of the variable `name`, or `default`."
    @spec get(String.t(), String.t() | nil) :: String.t() | nil
    def get(name, default \\ nil) when is_binary(name) do
      case LagrangeTestKit.Env.override(name) do
        {:ok, nil} -> default
        {:ok, value} -> value
        :unset -> default
        :error -> System.get_env(name, default)
      end
    end

    @doc "Every variable, the declared ones over the node's, without those declared unset."
    @spec all() :: %{String.t() => String.t()}
    def all do
      LagrangeTestKit.Env.overrides()
      |> Enum.reduce(System.get_env(), fn
        {name, value}, env when is_binary(value) -> Map.put(env, name, value)
        {name, _unset}, env -> Map.delete(env, name)
      end)
    end

    @doc "The `env:` a child process is started with so that it sees what `get/1` reads."
    @spec child() :: [{String.t(), String.t() | nil}]
    def child do
      for {name, value} <- LagrangeTestKit.Env.overrides(),
          do: {name, if(is_binary(value), do: value)}
    end
  else
    @doc "The value of the variable `name`, or `default`."
    @spec get(String.t(), String.t() | nil) :: String.t() | nil
    def get(name, default \\ nil) when is_binary(name), do: System.get_env(name, default)

    @doc "Every variable."
    @spec all() :: %{String.t() => String.t()}
    def all, do: System.get_env()

    @doc "The `env:` a child process is started with so that it sees what `get/1` reads."
    @spec child() :: [{String.t(), String.t() | nil}]
    def child, do: []
  end

  @doc """
  The value of `LAGRANGE_<name>`, else of `AXONN_<name>` until 2026-12-31, with
  one warning, else `default`.
  """
  @spec renamed(String.t(), String.t() | nil) :: String.t() | nil
  def renamed(name, default \\ nil) when is_binary(name) do
    with nil <- get("LAGRANGE_" <> name),
         old when is_binary(old) <- get("AXONN_" <> name) do
      deprecated("AXONN_" <> name, "LAGRANGE_" <> name)
      old
    else
      nil -> default
      new -> new
    end
  end

  defp deprecated(old, new) do
    unless :persistent_term.get({__MODULE__, old}, false) do
      :persistent_term.put({__MODULE__, old}, true)
      Logger.warning("#{old} is read until 2026-12-31; set #{new}")
    end
  end
end
