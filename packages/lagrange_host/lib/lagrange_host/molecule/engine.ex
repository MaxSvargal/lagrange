defmodule LagrangeHost.Molecule.Engine do
  @moduledoc """
  The tags a scenario skips because of the Docker engine under its container:
  `rootless_sandbox` on a rootless engine, whose container cannot map the
  serving account's subordinate range. ansible-playbook adds
  `ANSIBLE_SKIP_TAGS` to a scenario's own `--skip-tags`.
  """
  @moduledoc tier: :internal

  @doc "`env` with the skips of the engine `runner` reaches."
  @spec env(LagrangeHost.Molecule.runner(), [{String.t(), String.t()}]) ::
          [{String.t(), String.t()}]
  def env(runner, env) do
    case runner.("docker", ["info", "--format", "{{json .SecurityOptions}}"],
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        if out =~ "name=rootless",
          do: env ++ [{"ANSIBLE_SKIP_TAGS", "rootless_sandbox"}],
          else: env

      _ ->
        env
    end
  end
end
