defmodule Gatehouse.PassLineTest do
  @moduledoc "A pass line names its base, scope and count (`testing/FR-1235`)."
  # guards: Gatehouse.Gates
  use ExUnit.Case, async: true

  alias Gatehouse.{Base, Gates, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp git!(dir, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args],
        cd: dir,
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  # A checkout whose `main` tracks a bare remote's.
  setup %{tmp_dir: tmp} do
    remote = Path.join(tmp, "remote.git")
    work = Path.join(tmp, "work")
    git!(tmp, ["init", "-q", "--bare", "-b", "main", remote])
    git!(tmp, ["clone", "-q", remote, work])
    git!(work, ["checkout", "-q", "-B", "main"])
    File.write!(Path.join(work, "a.txt"), "a\n")
    git!(work, ["add", "-A"])
    git!(work, ["commit", "-q", "-m", "a"])
    git!(work, ["push", "-q", "-u", "origin", "main"])
    %{work: work, head: git!(work, ["rev-parse", "HEAD"])}
  end

  # Runs one precommit step that returns `report` in a child process, so the
  # step's own line is what the gate prints.
  defp run_step(repo, report) do
    File.write!(Path.join(repo, ".gatehouse.exs"), ~s([base: "main"]\n))

    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(repo)})

    defmodule Steps do
      def steps(:precommit),
        do: [%Gatehouse.Step{name: "loop.rehearsal", run: fn _ -> {:ok, #{inspect(report)}} end, fix: {:edit, "x"}}]
    end

    Gatehouse.Gates.main(:precommit, [gates: Steps], [])
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
    {out, 0} = System.cmd("elixir", paths ++ ["-e", script], cd: repo, stderr_to_stdout: true)
    out
  end

  @tag scenario: "testing/FR-1235/S1"
  test "the closing line names the base commit, its source and the tree",
       %{work: work, head: head} do
    {:ok, mirror} = Base.mirror(work, fetch_age: 0)

    line =
      Gatehouse.Config.with_override(:base_mirror, mirror, fn ->
        Gates.pass_line(:prepush, work)
      end)

    assert line =~ "prepush: green on base origin/main at #{String.slice(head, 0, 9)}"
    assert line =~ "mirror of main"
    assert line =~ ~r/, tree [0-9a-f]{12}$/
  end

  @tag scenario: "testing/FR-1235/S1"
  test "a step that judged a set names its scope and count", %{work: work} do
    report = %{scope: :all, judged: 37, unit: "changes", note: nil}

    assert Gates.judged_line(
             %Step{name: "loop.rehearsal", run: &Function.identity/1, fix: nil},
             report
           ) ==
             "loop.rehearsal: scope all, 37 changes judged"

    assert run_step(work, report) =~ "loop.rehearsal: scope all, 37 changes judged"
  end

  @tag scenario: "testing/FR-1235/S2"
  test "a step that judged nothing prints 0 and why", %{work: work} do
    report = %{
      scope: :touched,
      judged: 0,
      unit: "changes",
      note: "the diff touches no loop accounting file"
    }

    out = run_step(work, report)

    assert out =~
             "loop.rehearsal: scope touched, 0 changes judged: the diff touches no loop accounting file"
  end

  @tag scenario: "testing/FR-1235/S1"
  test "a green precommit prints the closing line too", %{work: work, head: head} do
    out = run_step(work, %{scope: :touched, judged: 1, unit: "changes", note: nil})

    assert out =~
             ~r/precommit: green on base main at #{String.slice(head, 0, 9)} \(from .*\), tree [0-9a-f]{12}/
  end

  test "a step that reports no count prints no judged line", %{work: work} do
    refute run_step(work, nil) =~ "judged"
  end
end
