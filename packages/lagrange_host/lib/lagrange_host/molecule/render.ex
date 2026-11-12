defmodule LagrangeHost.Molecule.Render do
  @moduledoc """
  Renders every task and template a Molecule scenario converges, with no container
  (`testing/FR-1004`). `priv/bin/render-roles.py` runs under the pinned ansible-core
  through `uvx` and walks the scenario's converge playbook with Ansible's own templar:
  a task whose `when` is false is skipped, every other one renders with undefined
  names failing. A name the scenario's `molecule.yml` lists under
  `provisioner.lagrange_render_unbound`, with a reason, renders and is reported as
  listed.
  """

  @helper "bin/render-roles.py"

  @type finding ::
          %{kind: :undefined, file: Path.t(), line: pos_integer(), name: String.t()}
          | %{kind: :listed, name: String.t(), reason: String.t()}
          | %{kind: :unfollowed, file: Path.t(), line: pos_integer(), what: String.t()}

  @doc """
  The findings for the scenario folder `folder`, its roles searched in `role_roots`
  under ansible-core `version`. `opts`: `:runner` (default `System.cmd/3`), `:env` (the
  environment the scenario's `lookup('env')` reads). Raises when the helper fails.
  """
  @spec scenario(Path.t(), [Path.t()], String.t(), keyword()) :: [finding()]
  def scenario(folder, role_roots, version, opts \\ []) do
    runner = Keyword.get(opts, :runner, &System.cmd/3)
    helper = Path.join(LagrangeHost.priv(), @helper)

    args = [
      "--from",
      "ansible-core==" <> version,
      "python",
      helper,
      folder,
      Enum.join(role_roots, ":")
    ]

    env = [{"ANSIBLE_NOCOLOR", "1"} | Keyword.get(opts, :env, [])]

    case runner.("uvx", args, stderr_to_stdout: true, env: env) do
      {out, 0} ->
        for "{" <> _ = line <- String.split(out, "\n", trim: true),
            do: finding(JSON.decode!(line))

      {out, status} ->
        raise ArgumentError, "#{@helper} exited #{status} on #{folder}:\n#{out}"
    end
  end

  defp finding(%{"kind" => "undefined", "file" => file, "line" => line, "name" => name}),
    do: %{kind: :undefined, file: file, line: line, name: name}

  defp finding(%{"kind" => "listed", "name" => name, "reason" => reason}),
    do: %{kind: :listed, name: name, reason: reason}

  defp finding(%{"kind" => "unfollowed", "file" => file, "line" => line, "what" => what}),
    do: %{kind: :unfollowed, file: file, line: line, what: what}
end
