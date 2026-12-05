defmodule Gatehouse.GateRunsFileTest do
  @moduledoc "A gate run keeps a running file from its start to its end (`observability/FR-039`)."
  # protects: observability/FR-039, the gate runner's running file
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: repo} do
    git = &System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | &1], cd: repo)
    File.write!(Path.join(repo, ".gitignore"), "_build/\nseen.json\n")
    File.write!(Path.join(repo, "a.txt"), "a\n")
    for args <- [~w(init -b main -q), ~w(add -A), ~w(commit -q -m a)], do: {_, 0} = git.(args)
    File.write!(Path.join(repo, "a.txt"), "b\n")
    {_, 0} = git.(~w(add -A))
    %{runs: Path.join(Path.dirname(Gatehouse.Events.path(repo)), "gate-runs")}
  end

  defp precommit(repo, last) do
    seen = Path.join(repo, "seen.json")

    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(repo)})

    defmodule Steps do
      def steps(:precommit),
        do: [
          %Gatehouse.Step{
            name: "compile",
            fix: {:edit, "x"},
            run: fn _ ->
              runs = Path.join(Path.dirname(Gatehouse.Events.path(#{inspect(repo)})), "gate-runs")
              files = Path.wildcard(Path.join(runs, "*.json"))
              File.write!(#{inspect(seen)}, JSON.encode!(Enum.map(files, &File.read!/1)))
              #{last}
            end
          }
        ]
    end

    Gatehouse.Gates.main(:precommit, [gates: Steps], [])
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
    loadavg = Path.join(repo, "_build/loadavg")
    File.mkdir_p!(Path.dirname(loadavg))
    File.write!(loadavg, "0.5 0.5 0.5\n")

    env = [
      {"GATEHOUSE_LOADAVG", loadavg},
      {"GATEHOUSE_SEAT_CPUS", "14"},
      {"GATEHOUSE_LOAD_PER_CPU", nil},
      {"GATEHOUSE_CHANGE", "c1"}
    ]

    {output, status} =
      System.cmd("elixir", paths ++ ["-e", script],
        cd: repo,
        env: Gatehouse.Tests.ChildEnv.env(env),
        stderr_to_stdout: true
      )

    seen = if File.exists?(seen), do: seen |> File.read!() |> JSON.decode!(), else: []
    {output, status, Enum.map(seen, &JSON.decode!/1)}
  end

  @tag scenario: "observability/FR-039/S1"
  test "a running gate keeps one record with its gate, change and start", %{
    tmp_dir: repo,
    runs: runs
  } do
    assert {_, 0, [record]} = precommit(repo, ":ok")
    assert %{"gate" => "precommit", "change" => "c1", "id" => id, "since" => since} = record
    assert is_binary(id)
    assert {:ok, _at, _} = DateTime.from_iso8601(since)
    assert record["repo"] == Path.basename(repo)
    assert Path.wildcard(Path.join(runs, "*.json")) == []
  end

  @tag scenario: "observability/FR-039/S2"
  test "a failed run removes its running file", %{tmp_dir: repo, runs: runs} do
    assert {output, status, [_record]} = precommit(repo, ~s[Mix.raise("broken")])
    assert status != 0, output
    assert Path.wildcard(Path.join(runs, "*.json")) == []
  end
end
