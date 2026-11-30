defmodule Gatehouse.GatesOutcomeTest do
  @moduledoc "`testing/FR-923`: what a step found is what the summary and the ledgers record."
  use ExUnit.Case, async: true

  alias Gatehouse.{Catches, Gates, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @openspec_failure "fail product precommit: openspec.ash.sync (lagrange 3a1f)"

  defp step(name, run, opts \\ []) do
    Map.merge(
      %Step{name: name, run: fn argv -> run.(argv) end, fix: {:edit, "x"}},
      Map.new(opts)
    )
  end

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp repo(dir) do
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "a.txt"), "a\n")
    File.write!(Path.join(dir, ".gitignore"), "/_build/\n")
    git(dir, ~w(init --quiet --initial-branch=main))
    git(dir, ~w(add -A))
    git(dir, ~w(-c user.name=t -c user.email=t@t commit --quiet -m fixture))
    dir
  end

  defp head(dir) do
    {sha, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: dir)
    String.trim(sha)
  end

  defp statuses(results), do: Enum.map(results, &{&1.step.name, &1.status})

  @tag scenario: "testing/FR-923/S1"
  test "a canary failure is warned in the summary and the ledger, and the gate passes", %{
    tmp_dir: tmp
  } do
    repo = repo(Path.join(tmp, "repo"))
    results = Gates.run([step("canary", fn _ -> {:warned, @openspec_failure} end)])

    assert statuses(results) == [{"canary", :warned}]
    assert Gates.report("prepush", results) == {:warned, "canary"}

    assert_received {:mix_shell, :info, ["\nprepush:\n" <> summary]}
    assert summary =~ ~r/canary\s+warned/
    assert summary =~ "openspec.ash.sync"

    Catches.record(repo, "prepush", results)
    [row] = repo |> Catches.path() |> File.read!() |> String.split("\n", trim: true)

    assert [_time, "prepush", "canary", "warned", _seconds, _head, @openspec_failure] =
             String.split(row, "\t")
  end

  @tag subject: "Gatehouse.Gates/report-prints-invalid-bytes"
  test "a failed step whose output holds invalid UTF-8 is reported, not crashed on" do
    results = Gates.run([step("bytes", fn _ -> {:error, "boom \xff\xfe here"} end)])

    assert_raise Mix.Error, fn -> Gates.report("gate", results) end
    assert_received {:mix_shell, :error, ["\nbytes failed:\n" <> message]}
    assert String.valid?(message)
    assert message =~ "boom"
  end

  @tag subject: "Gatehouse.Gates/outcome-values"
  test "a step's return is its outcome, and only failed and blocked stop the gate" do
    results =
      Gates.run([
        step("clean", fn _ -> :ok end),
        step("anything", fn _ -> :done end),
        step("found", fn _ -> {:warned, "one finding"} end),
        step("off", fn _ -> {:skipped, "LAGRANGE_CANARY=0"} end, needs: ["found"]),
        step("error", fn _ -> {:error, "broke"} end),
        step("after error", fn _ -> :ok end, needs: ["error"])
      ])

    assert statuses(results) == [
             {"clean", :ok},
             {"anything", :ok},
             {"found", :warned},
             {"off", :skipped},
             {"error", :failed},
             {"after error", :blocked}
           ]

    assert %{message: "LAGRANGE_CANARY=0"} = Enum.find(results, &(&1.status == :skipped))
    assert Gates.report("gate", Enum.take(results, 4)) == {:warned, "found"}
    assert_raise Mix.Error, fn -> Gates.report("gate", results) end
  end

  @tag subject: "Gatehouse.Gates/skipped-is-not-a-pass"
  test "a skipped step reruns and says why in the summary", %{tmp_dir: tmp} do
    repo = repo(Path.join(tmp, "repo"))
    ledger = Path.join(repo, "_build/prepush.passed")
    off = step("canary", fn _ -> {:skipped, "LAGRANGE_CANARY=0"} end)

    assert [%{status: :skipped}] = Gates.run_with_ledger([off], ledger, root: repo)
    assert [%{status: :skipped} = result] = Gates.run_with_ledger([off], ledger, root: repo)
    assert Gates.summary([result]) =~ ~r/canary\s+skipped.*LAGRANGE_CANARY=0/
  end

  @tag subject: "Gatehouse.Gates/warned-replays-its-finding"
  test "a warned step on the same state reports its finding again without rerunning", %{
    tmp_dir: tmp
  } do
    repo = repo(Path.join(tmp, "repo"))
    ledger = Path.join(repo, "_build/prepush.passed")
    test_pid = self()

    warned =
      step("canary", fn _ ->
        send(test_pid, :ran)
        {:warned, "two\nlines"}
      end)

    assert [%{status: :warned}] = Gates.run_with_ledger([warned], ledger, root: repo)
    assert_received :ran

    assert [%{status: :earlier, message: "two lines"} = again] =
             Gates.run_with_ledger([warned], ledger, root: repo)

    refute_received :ran
    assert Gates.summary([again]) =~ ~r/canary\s+warned earlier.*two lines/
  end

  @tag scenario: "testing/FR-923/S2"
  test "a product that moved reruns a step with the same framework source", %{tmp_dir: tmp} do
    repo = repo(Path.join(tmp, "repo"))
    product = repo(Path.join(tmp, "product"))
    ledger = Path.join(repo, "_build/prepush.passed")
    canary = step("canary", fn _ -> :ok end, inputs: fn -> head(product) end)

    assert statuses(Gates.run_with_ledger([canary], ledger, root: repo)) == [{"canary", :ok}]
    assert statuses(Gates.run_with_ledger([canary], ledger, root: repo)) == [{"canary", :earlier}]

    git(product, ~w(-c user.name=t -c user.email=t@t commit --quiet --allow-empty -m moved))

    assert statuses(Gates.run_with_ledger([canary], ledger, root: repo)) == [{"canary", :ok}]
  end

  @tag subject: "Gatehouse.Gates/unresolved-inputs-never-reuse"
  test "a step whose inputs cannot be read is never reused", %{tmp_dir: tmp} do
    repo = repo(Path.join(tmp, "repo"))
    ledger = Path.join(repo, "_build/prepush.passed")
    canary = step("canary", fn _ -> :ok end, inputs: fn -> nil end)

    assert statuses(Gates.run_with_ledger([canary], ledger, root: repo)) == [{"canary", :ok}]
    assert statuses(Gates.run_with_ledger([canary], ledger, root: repo)) == [{"canary", :ok}]
  end

  @tag subject: "Gatehouse.Gates/ledger-reads-old-rows"
  test "a two-column ledger row still counts for a step without inputs", %{tmp_dir: tmp} do
    repo = repo(Path.join(tmp, "repo"))
    ledger = Path.join(repo, "_build/prepush.passed")
    File.mkdir_p!(Path.dirname(ledger))
    File.write!(ledger, "whole\t#{Gates.tree_hash(repo)}\n")

    assert statuses(Gates.run_with_ledger([step("whole", fn _ -> :ok end)], ledger, root: repo)) ==
             [{"whole", :earlier}]
  end

  @tag subject: "Gatehouse.Gates/precommit-all"
  test "precommit --all scopes nothing out; plain precommit reads the diff" do
    scoped = step("scoped", fn _ -> :ok end, paths: ["lib/**"])

    assert Gates.scope(:precommit, []) == :diff
    assert statuses(Gates.run([scoped], changed: [])) == [{"scoped", :unaffected}]

    assert statuses(Gates.run([scoped], changed: Gates.scope(:precommit, all: true))) ==
             [{"scoped", :ok}]
  end
end
