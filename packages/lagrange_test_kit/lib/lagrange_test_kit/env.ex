defmodule LagrangeTestKit.Env do
  @moduledoc """
  The OS variables for one test (`testing/FR-049`): what a product's
  environment reader returns in the test process and the processes it
  starts, and in no other test. The node's OS variables are never written.
  """

  alias LagrangeTestKit.Config

  @doc """
  Declares each `{name, value}` of `env` for the calling test, over any
  declared before; a `nil` value reads as unset. Nothing to restore: it ends
  with the test. Also the `env:` tag.
  """
  @spec with_env(Enumerable.t()) :: :ok
  def with_env(env) do
    Config.with_config(
      __MODULE__,
      Map.new(env, fn
        {name, nil} -> {to_string(name), Config.unset()}
        {name, value} -> {to_string(name), to_string(value)}
      end)
    )
  end

  @doc false
  @spec override(String.t()) :: {:ok, String.t() | nil} | :unset | :error
  def override(name), do: Config.override(__MODULE__, name)

  @doc false
  @spec overrides() :: %{String.t() => term()}
  def overrides, do: Config.overrides(__MODULE__)

  @doc false
  @spec get(String.t(), String.t() | nil) :: String.t() | nil
  def get(name, default \\ nil) do
    case override(name) do
      {:ok, nil} -> default
      {:ok, value} -> value
      :unset -> default
      :error -> System.get_env(name, default)
    end
  end

  @doc false
  @spec renamed(map(), String.t()) :: String.t() | nil
  def renamed(env, name) do
    with nil <- env["LAGRANGE_" <> name],
         old when is_binary(old) <- env["AXONN_" <> name] do
      deprecated("AXONN_" <> name, "LAGRANGE_" <> name)
      old
    end
  end

  defp deprecated(old, new) do
    unless :persistent_term.get({__MODULE__, old}, false) do
      :persistent_term.put({__MODULE__, old}, true)
      IO.puts(:stderr, "#{old} is read until 2026-12-31; set #{new}")
    end
  end

  @doc false
  @spec both(String.t(), String.t()) :: [{String.t(), String.t()}]
  def both(name, value), do: [{"LAGRANGE_" <> name, value}, {"AXONN_" <> name, value}]
end
