defmodule Axonn.TestKit.Env do
  @moduledoc """
  The OS environment for one test (`testing/FR-049`): what `Axonn.Env` reads
  in the test process and the processes it starts, and in no other test. The
  node's environment is never written.
  """

  @doc """
  Declares each `{name, value}` of `env` for the calling test, over any
  declared before; a `nil` value reads as unset. Nothing to restore: it ends
  with the test. Also the `env:` tag.
  """
  @spec with_env(Enumerable.t()) :: :ok
  def with_env(env) do
    Axonn.TestKit.Config.with_config(
      Axonn.Env,
      Map.new(env, fn
        {name, nil} -> {to_string(name), {Axonn.Config, :unset}}
        {name, value} -> {to_string(name), to_string(value)}
      end)
    )
  end
end
