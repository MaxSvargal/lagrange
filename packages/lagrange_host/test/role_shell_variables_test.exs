# protects: deployment/FR-2204 the build a converge makes lies in the steward's checkout, not in the converge's own directory
# guards: every task of the roles whose command line holds a shell's `$PWD`, `$HOME` or the like
defmodule LagrangeHost.RoleShellVariablesTest do
  use ExUnit.Case, async: true

  # The command module replaces these by the converge's own values before the shell of the task starts.
  @inherited ~r/\$\{?(?:PWD|OLDPWD|HOME|PATH|USER|LOGNAME|SHELL|TERM|LANG|LC_ALL|TMPDIR)\b/

  @tag scenario: "deployment/FR-2204/S1"
  test "a task whose command line holds an inherited shell variable leaves it to the shell" do
    roles = LagrangeHost.package_roles()

    defaults =
      for file <- Path.wildcard(roles <> "/*/defaults/*.yml"),
          {name, text} when is_binary(text) <- YamlElixir.read_from_file!(file),
          text =~ @inherited,
          do: name

    assert "lagrange_steward_build_script" in defaults

    found =
      for file <- Path.wildcard(roles <> "/*/{tasks,handlers}/*.yml"),
          task <- file |> YamlElixir.read_from_file!() |> List.wrap() |> Enum.flat_map(&tasks/1),
          command = task["ansible.builtin.command"],
          text = inspect(command, limit: :infinity, printable_limit: :infinity),
          text =~ @inherited or Enum.any?(defaults, &(text =~ ~r/\b#{&1}\b/)),
          do: {command["expand_argument_vars"], Path.relative_to(file, roles), task["name"]}

    assert length(found) >= 3
    assert [] == for({value, file, name} <- found, value != false, do: {file, name})
  end

  defp tasks(%{"block" => block} = task),
    do: Enum.flat_map(block ++ (task["rescue"] || []) ++ (task["always"] || []), &tasks/1)

  defp tasks(task) when is_map(task), do: [task]
end
