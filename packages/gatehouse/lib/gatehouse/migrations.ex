defmodule Gatehouse.Migrations do
  @moduledoc """
  The `:migrations` step (`coding-loop/FR-10242`): when the diff touches a
  migration or a resource snapshot, the project's migration chain builds on
  an empty database, through its test helper's template build
  (`mix test --exclude test`, no test runs). A red names the migration it
  broke at. A landing runs it with the static steps of `Gatehouse.StaticCheck`.
  """
  @moduledoc tier: :public

  @paths ["**/priv/repo/*migrations/*.exs", "**/priv/resource_snapshots/**"]
  @migration ~r{[\w./-]*priv/repo/\w*migrations/\d+_\w+\.exs}

  @doc "The globs whose change makes the step run."
  @spec paths() :: [String.t()]
  def paths, do: @paths

  @doc "The step's run on the project at `root`: skipped unless `changed` touches `paths/0`."
  @spec run(Path.t(), [Path.t()] | nil) :: :ok | {:error, String.t()}
  def run(root, changed) do
    if is_list(changed) and not Enum.any?(changed, &Gatehouse.Glob.match?(@paths, &1)) do
      Mix.shell().info("migrations: no migration or resource snapshot changed")
    else
      build(root, ".", [], Gatehouse.Config.override(:mix) || "mix")
    end
  end

  @doc """
  Builds the migration chain of `project`, a directory of `root`, on an empty database:
  `mix test --exclude test` under `MIX_ENV=test` with `DATABASE_URL` unset and
  `env` added, run by the executable `mix`. `:ok`, or `{:error,
  message}` naming the migration and the output's last lines.
  """
  @spec build(Path.t(), Path.t(), [{String.t(), String.t() | nil}], String.t()) ::
          :ok | {:error, String.t()}
  def build(root, project, env \\ [], mix \\ "mix") do
    dir = Path.join(root, project)
    env = [{"MIX_ENV", "test"}, {"DATABASE_URL", nil} | env]

    case System.cmd(mix, ["test", "--exclude", "test"], cd: dir, env: env, stderr_to_stdout: true) do
      {_out, 0} ->
        :ok

      {out, _status} ->
        at = with file when is_binary(file) <- failed(out), do: " at " <> file

        {:error,
         "the migration chain of #{project} does not build on a scratch database#{at}:\n" <>
           (out |> String.split("\n", trim: true) |> Enum.take(-20) |> Enum.join("\n"))}
    end
  end

  @doc "The migration file `output` names, or nil."
  @spec failed(String.t()) :: String.t() | nil
  def failed(output) do
    with [file | _] <- Regex.run(@migration, output), do: file
  end
end
