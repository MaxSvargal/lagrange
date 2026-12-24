# protects: testing/FR-2053 and testing/FR-2054, a gate's table opens with the apps compiled before its first step, and a
# dependency recompiled on a cloned build of the same mix.lock is warned without changing the verdict.
defmodule Gatehouse.GatesDepsCompileTest do
  # guards: Gatehouse.Gates, Gatehouse.Gates.DepsCompile
  use ExUnit.Case, async: true

  alias Gatehouse.Events

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: repo} do
    git = &System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | &1], cd: repo)
    File.write!(Path.join(repo, ".gitignore"), "_build/\ndeps/\n")
    File.write!(Path.join(repo, ".gatehouse.exs"), ~s([base: "main"]\n))
    File.write!(Path.join(repo, "mix.lock"), "%{}\n")
    for args <- [~w(init -b main -q), ~w(add -A), ~w(commit -q -m a)], do: {_, 0} = git.(args)
    for app <- ~w(ash spark), do: File.mkdir_p!(Path.join([repo, "deps", app]))
    %{start: System.os_time(:second) - 40}
  end

  defp built(repo, app, at) do
    path = Path.join([repo, "_build/dev/lib", app, ".mix/compile.elixir"])
    File.mkdir_p!(Path.dirname(path))
    File.touch!(path, at)
  end

  defp stamp(repo, lock) do
    hash = Base.encode16(:crypto.hash(:sha256, lock), case: :lower)

    File.write!(
      Path.join(repo, "_build/.gatehouse-clone"),
      "/warm\n2026-12-24T00:00:00Z\n#{hash}\n"
    )
  end

  # The gate runs in a child, whose VM start is the one given here, on a tree no earlier run recorded.
  defp gate(repo, start, step \\ ":ok") do
    File.write!(Path.join(repo, "a.txt"), "#{System.unique_integer()}\n")
    {_, 0} = System.cmd("git", ~w(add -A), cd: repo)

    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(repo)})
    Gatehouse.Config.put_override(:vm_started_at, #{start})
    Gatehouse.Config.put_override(:loadavg, 0.5)

    defmodule Steps do
      def steps(:precommit), do: [%Gatehouse.Step{name: "check", run: fn _ -> #{step} end, fix: {:edit, "x"}}]
    end

    Gatehouse.Gates.main(:precommit, [gates: Steps], [])
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    {output, code} =
      System.cmd("elixir", paths ++ ["-e", script],
        cd: repo,
        env: Gatehouse.Tests.ChildEnv.env([{"MIX_ENV", "dev"}, {"GATEHOUSE_BASE", ""}]),
        stderr_to_stdout: true
      )

    [row, _check] = output |> String.split("\nprecommit:\n") |> List.last() |> rows()
    events = Events.read(repo, kind: "gate_step", with_test: true)
    event = Enum.find(Enum.reverse(events), &(&1["data"]["step"] == "deps_compile"))
    %{row: row, code: code, output: output, event: event["data"]}
  end

  defp rows(table),
    do: table |> String.split("\n") |> Enum.filter(&(&1 =~ ~r/^  (deps compile|check) /))

  @tag scenario: "testing/FR-2053/S1"
  test "a warm build shows zero", %{tmp_dir: repo, start: start} do
    for app <- ~w(ash spark), do: built(repo, app, start - 60)

    assert %{code: 0, row: row, event: %{"apps" => 0, "names" => []}} = gate(repo, start)
    assert row =~ ~r/^  deps compile  ok .*0 apps/
  end

  @tag scenario: "testing/FR-2053/S2"
  test "recompiled apps are counted and named", %{tmp_dir: repo, start: start} do
    for app <- ~w(ash gatehouse_openspec spark), do: built(repo, app, start + 5)
    built(repo, "jason", start - 60)

    assert %{code: 0, row: row, event: event} = gate(repo, start)
    assert row =~ "3 apps: ash, gatehouse_openspec, spark"
    assert %{"apps" => 3, "names" => ["ash", "gatehouse_openspec", "spark"]} = event
    assert event["seconds"] >= 40
  end

  @tag scenario: "testing/FR-2054/S1"
  test "a dependency recompiled on a cloned build", %{tmp_dir: repo, start: start} do
    built(repo, "ash", start + 5)
    stamp(repo, "%{}\n")

    assert %{code: 0, row: row, event: %{"status" => "warned"}, output: output} =
             gate(repo, start)

    assert row =~ "warned"

    assert output =~
             "1 dependency apps recompiled on a build cloned from /warm with the same mix.lock (ceiling 0): ash"

    assert %{code: 1, event: %{"status" => "warned"}} = gate(repo, start, ~s({:error, "red"}))
  end

  @tag scenario: "testing/FR-2054/S2"
  test "a changed lock or a path package is not a finding", %{tmp_dir: repo, start: start} do
    built(repo, "ash", start + 5)
    stamp(repo, "%{other: 1}\n")
    assert %{event: %{"status" => "ok", "apps" => 1}} = gate(repo, start)

    built(repo, "ash", start - 60)
    built(repo, "gatehouse_openspec", start + 5)
    stamp(repo, "%{}\n")
    assert %{event: %{"status" => "ok", "apps" => 1}} = gate(repo, start)
  end
end
