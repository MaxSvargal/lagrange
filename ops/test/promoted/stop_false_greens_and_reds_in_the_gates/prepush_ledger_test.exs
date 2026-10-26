defmodule Axonn.Promoted.StopFalseGreensAndRedsInTheGates.PrepushLedgerTest do
  @moduledoc """
  Promoted out of the archived change stop-false-greens-and-reds-in-the-gates.

  `verification/FR-069/S1` -- a merge after a partial run reruns the steps it touches.
  `verification/FR-069/S2` -- fixing the failed step keeps unrelated steps skipped.
  `verification/FR-069/S3` -- an unchanged tree skips every recorded step.
  `verification/FR-069/S4` -- a name-only ledger skips nothing.

  Each test runs stub steps through `Gatehouse.Gates.run_with_ledger/3` against a
  scratch repository, with `Ops.DiffScope.plan/3` reading that repository.
  """
  use ExUnit.Case, async: true
  @moduletag :tmp_dir

  alias Gatehouse.Gates
  alias Gatehouse.Step

  @lib "apps/axonn/lib/axonn/thing.ex"

  setup %{tmp_dir: repo} do
    write(repo, @lib, "defmodule Axonn.Thing do\n  # one\n  def x, do: 1\nend\n")
    write(repo, ".gitignore", "/_build/\n")
    git!(repo, ~w(init -q -b main))
    git!(repo, ~w(config user.email t@example.com))
    git!(repo, ~w(config user.name Test))
    git!(repo, ~w(add -A))
    git!(repo, ~w(commit -q -m Start))

    {:ok, repo: repo, ledger: Path.join(repo, "_build/prepush.passed")}
  end

  defp planner(repo) do
    fn scope, paths -> Ops.DiffScope.plan(scope, paths, &File.read(Path.join(repo, &1))) end
  end

  defp step(name, outcome \\ :ok) do
    me = self()
    real = Enum.find(Ops.Gates.list(:precommit), %{scope: nil, paths: nil}, &(&1.name == name))

    run = fn _argv ->
      send(me, {:ran, name})
      if outcome == :ok, do: :ok, else: {:error, "#{name} failed"}
    end

    struct!(Step, name: name, scope: real.scope, paths: real.paths, run: run, fix: {:edit, "x"})
  end

  defp run(repo, ledger, steps) do
    steps
    |> Gates.run_with_ledger(ledger, root: repo, planner: planner(repo))
    |> Map.new(&{&1.step.name, &1.status})
  end

  defp flush do
    receive do
      {:ran, _} -> flush()
    after
      0 -> :ok
    end
  end

  @tag scenario: "verification/FR-069/S1"
  test "verification/FR-069/S1: a merge that changes an .ex file reruns format and source_rules",
       %{repo: repo, ledger: ledger} do
    git!(repo, ~w(checkout -q -b work))

    steps = [
      step("format"),
      step("source_rules"),
      step("test.affected")
    ]

    first = run(repo, ledger, steps)
    assert first == %{"format" => :ok, "source_rules" => :ok, "test.affected" => :ok}
    flush()

    git!(repo, ~w(checkout -q main))
    write(repo, @lib, "defmodule Axonn.Thing do\n  # one\n  def x, do: 2\nend\n")
    git!(repo, ~w(commit -q -am Change))
    git!(repo, ~w(checkout -q work))
    git!(repo, ~w(merge -q --no-edit main))

    second = run(repo, ledger, steps)
    assert second == %{"format" => :ok, "source_rules" => :ok, "test.affected" => :ok}
    assert_received {:ran, "format"}
    assert_received {:ran, "source_rules"}
    assert_received {:ran, "test.affected"}
  end

  @tag scenario: "verification/FR-069/S2"
  test "verification/FR-069/S2: a comment fix outside every gettext source keeps gettext skipped",
       %{repo: repo, ledger: ledger} do
    first =
      run(repo, ledger, [
        step("gettext"),
        step("lint.comments", :fail)
      ])

    assert first == %{"gettext" => :ok, "lint.comments" => :failed}
    flush()

    write(repo, @lib, "defmodule Axonn.Thing do\n  # two\n  def x, do: 1\nend\n")

    second =
      run(repo, ledger, [step("gettext"), step("lint.comments")])

    assert second == %{"gettext" => :earlier, "lint.comments" => :ok}
    refute_received {:ran, "gettext"}
    assert_received {:ran, "lint.comments"}
  end

  @tag scenario: "verification/FR-069/S3"
  test "verification/FR-069/S3: an unchanged tree skips every recorded step but compile",
       %{repo: repo, ledger: ledger} do
    write(repo, "notes.txt", "untracked\n")
    steps = [step("compile"), step("format"), step("openspec.check")]

    assert run(repo, ledger, steps) == %{
             "compile" => :ok,
             "format" => :ok,
             "openspec.check" => :ok
           }

    flush()
    refute File.read!(ledger) =~ ~r/^compile\t/m

    assert run(repo, ledger, steps) == %{
             "compile" => :ok,
             "format" => :earlier,
             "openspec.check" => :earlier
           }

    assert_received {:ran, "compile"}
    refute_received {:ran, "format"}
  end

  @tag scenario: "verification/FR-069/S4"
  test "verification/FR-069/S4: a ledger of bare names skips nothing",
       %{repo: repo, ledger: ledger} do
    write(repo, "_build/prepush.passed", "format\nopenspec.check\n")

    assert run(repo, ledger, [step("format"), step("openspec.check")]) == %{
             "format" => :ok,
             "openspec.check" => :ok
           }

    assert_received {:ran, "format"}
    assert_received {:ran, "openspec.check"}
  end

  defp write(repo, path, text) do
    File.mkdir_p!(Path.dirname(Path.join(repo, path)))
    File.write!(Path.join(repo, path), text)
  end

  defp git!(repo, args) do
    {out, 0} = System.cmd("git", args, cd: repo, stderr_to_stdout: true)
    out
  end
end
