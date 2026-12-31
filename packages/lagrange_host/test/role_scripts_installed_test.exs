# protects: deployment/FR-359 and every other role script: a script a role ships in its files directory is the
# source of a copy or template task of that role, or the command of its script task or an argument a command task
# looks up, so a host gets what the role ships, unless a task of the role removes it from the host;
# lagrange-verdict and lagrange-verdicts sat in loop_host/files with no task, and every gate that calls the
# writer by `command -v` recorded nothing
defmodule LagrangeHost.RoleScriptsInstalledTest do
  use ExUnit.Case, async: true

  @roles Path.join(LagrangeHost.priv(), "ansible/roles")

  defp tasks(file) do
    file
    |> YamlElixir.read_from_file!()
    |> List.wrap()
    |> Enum.flat_map(&flatten/1)
  end

  defp flatten(%{} = task) do
    nested = for key <- ~w(block rescue always), is_list(task[key]), t <- task[key], do: t
    [task | Enum.flat_map(nested, &flatten/1)]
  end

  defp flatten(_), do: []

  # The file names a task takes from the role: a copy or template `src` (a looped `{{ item... }}` source reads the
  # loop's rows), the first word of a script task's command, a file a command's argument looks up, or a retired
  # script the task removes.
  defp sources(task) do
    copied =
      for mod <- ["ansible.builtin.copy", "ansible.builtin.template"],
          %{"src" => src} <- [task[mod]],
          name <- expand(src, task["loop"]),
          do: name

    run =
      case task["ansible.builtin.script"] do
        %{"cmd" => cmd} -> [cmd]
        cmd when is_binary(cmd) -> [cmd]
        _ -> []
      end

    looked_up =
      with %{"argv" => argv} when is_list(argv) <- task["ansible.builtin.command"] do
        for arg <- argv,
            [_, name] <-
              Regex.scan(
                ~r/^\{\{ lookup\('ansible\.builtin\.file', '([^']+)'\) \}\}$/,
                to_string(arg)
              ),
            do: name
      else
        _ -> []
      end

    removed =
      case task["ansible.builtin.file"] do
        %{"state" => "absent", "path" => path} -> [path]
        _ -> []
      end

    looked_up ++
      Enum.map(copied ++ removed, &Path.basename/1) ++
      Enum.map(run, &(&1 |> String.split() |> List.first() |> to_string()))
  end

  defp expand(src, rows) when is_binary(src) do
    if String.contains?(src, "{{ item") and is_list(rows) do
      for row <- rows,
          value = if(is_map(row), do: row["src"], else: row),
          is_binary(value),
          do: value
    else
      [String.replace(src, "{{ role_path }}/files/", "")]
    end
  end

  defp expand(_, _), do: []

  defp script?(path),
    do:
      File.regular?(path) and
        match?({:ok, "#!" <> _}, File.open(path, [:read], &IO.binread(&1, 2)))

  test "every script in a role's files directory is installed or run by a task of that role" do
    unused =
      for role <- File.ls!(@roles),
          File.dir?(Path.join([@roles, role, "files"])),
          used =
            Path.wildcard(Path.join([@roles, role, "tasks", "**/*.yml"]))
            |> Enum.flat_map(&tasks/1)
            |> Enum.flat_map(&sources/1)
            |> MapSet.new(),
          path <- Path.wildcard(Path.join([@roles, role, "files", "**/*"])),
          script?(path),
          name = Path.relative_to(path, Path.join([@roles, role, "files"])),
          name not in used,
          do: "#{role}/files/#{name}"

    assert unused == [],
           "shipped but installed by no task: #{Enum.join(unused, ", ")}; add a copy task that installs each"
  end
end
