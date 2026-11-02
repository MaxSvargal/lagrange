defmodule Gatehouse.UsageRules do
  @moduledoc """
  Holds what `mix usage_rules.sync` generates to the rules it comes from
  (`verification/FR-990`). The check is a subprocess, since `--check` halts the
  VM when the sync would write, and runs in `dev` whatever the gate's
  environment, since `usage_rules` is a dev-only dependency.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Config

  @env [{"MIX_ENV", "dev"}, {"MIX_BUILD_PATH", nil}]

  @doc "Raises with the sync's output when it would change a file under `root`."
  @spec check(Path.t()) :: :ok
  def check(root \\ Config.root()) do
    case System.cmd("mix", ["usage_rules.sync", "--check"],
           cd: root,
           env: @env,
           stderr_to_stdout: true
         ) do
      {_output, 0} -> :ok
      {output, _status} -> Mix.raise("#{output}\nThe generated skills lag their usage rules.")
    end
  end
end
