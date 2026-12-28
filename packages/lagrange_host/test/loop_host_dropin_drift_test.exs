# protects: coding-loop/FR-10317 converge removes a stale runtime drop-in of a loop unit, keeps the declared ones and
# names a drop-in it does not declare
defmodule LagrangeHost.LoopHostDropinDriftTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @task "The loop unit keeps only its declared drop-ins"

  defp step do
    LagrangeHost.package_roles()
    |> Path.join("loop_host/tasks/repo.yml")
    |> YamlElixir.read_from_file!()
    |> Enum.find(&(&1["name"] == @task))
  end

  @tag scenario: "coding-loop/FR-10317/S3"
  test "a stale 60- drop-in goes, the declared stay and a hand drop-in is named", %{tmp_dir: dir} do
    assert %{"ansible.builtin.command" => %{"argv" => ["sh", "-c", script, "sh", _, _]}} = step()

    unit = Path.join(dir, "lagrange-loop-resher.service")

    planted =
      ~w(10-loop-slice.conf 20-row-env.conf 60-resher-runtime.conf 60-old-runtime.conf 99-hand.conf)

    for name <- planted do
      File.mkdir_p!(unit <> ".d")

      File.write!(
        Path.join(unit <> ".d", name),
        ~s|[Service]\nEnvironment="LAGRANGE_PATH=/elsewhere"\n|
      )
    end

    {out, 0} = System.cmd("sh", ["-c", script, "sh", unit, "yes"])

    assert Enum.sort(File.ls!(unit <> ".d")) ==
             ~w(10-loop-slice.conf 20-row-env.conf 60-resher-runtime.conf 99-hand.conf)

    assert String.split(out, "\n", trim: true) == [
             "removed 60-old-runtime.conf",
             "unknown 99-hand.conf"
           ]

    # A row that no longer names a runtime keeps no runtime drop-in: the watch follows its pin.
    {out, 0} = System.cmd("sh", ["-c", script, "sh", unit, "no"])
    assert "removed 60-resher-runtime.conf" in String.split(out, "\n", trim: true)

    assert {"", 0} = System.cmd("sh", ["-c", script, "sh", Path.join(dir, "none.service"), "no"])
  end

  # A name no task registers fails this condition, but only when nothing before it moved, so
  # each converge of an unchanged row printed a failure (2026-12-28).
  test "each result the restart of a watch reads is registered by the role" do
    tasks = Path.join(LagrangeHost.package_roles(), "loop_host/tasks")

    restart =
      tasks
      |> Path.join("repo.yml")
      |> YamlElixir.read_from_file!()
      |> Enum.find(&String.starts_with?(&1["name"], "With watch, a running unit is restarted"))

    condition = Enum.find(restart["when"], &(&1 =~ "is changed"))
    names = ~r/lagrange_repo_\w+/ |> Regex.scan(condition) |> List.flatten() |> Enum.uniq()
    sources = tasks |> Path.join("*.yml") |> Path.wildcard() |> Enum.map_join(&File.read!/1)

    assert "lagrange_repo_unit_dropins" in names
    assert Enum.reject(names, &(sources =~ "register: #{&1}\n")) == []
  end
end
