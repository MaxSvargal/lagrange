# protects: a copy or template task writes only into a directory every Ubuntu has or one its role creates, so a minimal host does not fail with "Destination directory does not exist"
defmodule LagrangeHost.RoleDestDirsTest do
  use ExUnit.Case, async: true

  @roles Path.join(LagrangeHost.priv(), "ansible/roles")

  @always ~w(
    /etc
    /etc/apparmor.d
    /etc/apt/apt.conf.d
    /etc/apt/sources.list.d
    /etc/ssh/sshd_config.d
    /etc/sudoers.d
    /etc/sysctl.d
    /etc/systemd/system
    /etc/tmpfiles.d
    /usr/local/bin
    /usr/local/sbin
    /etc/postgresql/*/*/conf.d
    /etc/stunnel
    /etc/fail2ban/jail.d
    /etc/*
  )

  # /etc/stunnel comes with the stunnel4 package the backups role installs, /etc/fail2ban/jail.d with the
  # fail2ban package the access role installs; /etc/PRODUCT is
  # made by the accounts role, which runs before platform.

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

  defp norm(path), do: Regex.replace(~r/\{\{.*?\}\}/, to_string(path), "*")

  defp glob?(pattern, path) do
    regex =
      pattern
      |> Regex.escape()
      |> String.replace("\\*", "[^/]*")
      |> then(&Regex.compile!("^#{&1}$"))

    Regex.match?(regex, path)
  end

  test "every copy and template destination directory exists on a minimal host or is created by its role" do
    offenders =
      for role <- File.ls!(@roles),
          tasks =
            Path.wildcard(Path.join([@roles, role, "tasks", "*.yml"])) |> Enum.flat_map(&tasks/1),
          made =
            for(
              %{"ansible.builtin.file" => %{"state" => "directory", "path" => p}} <- tasks,
              do: norm(p) |> String.trim_trailing("/")
            ),
          %{} = task <- tasks,
          mod <- ["ansible.builtin.copy", "ansible.builtin.template"],
          %{"dest" => dest} <- [task[mod]],
          parent = dest |> norm() |> Path.dirname(),
          String.starts_with?(parent, "/etc") or String.starts_with?(parent, "/usr"),
          not Enum.any?(@always ++ made, &glob?(&1, parent)),
          do: "#{role}: #{dest}"

    assert Enum.uniq(offenders) == []
  end
end
