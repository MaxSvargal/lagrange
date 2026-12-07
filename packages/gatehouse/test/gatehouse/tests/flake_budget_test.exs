defmodule Gatehouse.Tests.FlakeBudgetTest do
  @moduledoc "`testing/FR-916`: a test over its flake budget is reported, and blocks the push that touches it."
  # protects: the budget fails only a push that touches the flaky test, and never on a burst
  use ExUnit.Case, async: true

  alias Gatehouse.Catches
  alias Gatehouse.Tests.FlakeBudget

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @now ~U[2026-12-06 12:00:00Z]
  @test_file "app/test/flaky_test.exs"
  @worker_file "app/lib/worker.ex"
  @name "test sometimes fails"

  setup %{tmp_dir: root} do
    git = fn args -> {_, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true) end
    git.(["init", "-b", "main", "-q"])
    for file <- [@test_file, @worker_file], do: write(root, file, "# #{file}\n")
    git.(["add", "-A"])
    git.(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "fixture"])
    %{root: root, blob: blob(root, @test_file), worker_blob: blob(root, @worker_file)}
  end

  defp write(root, file, text) do
    File.mkdir_p!(Path.dirname(Path.join(root, file)))
    File.write!(Path.join(root, file), text)
  end

  defp blob(root, file) do
    {out, 0} = System.cmd("git", ["rev-parse", "HEAD:" <> file], cd: root)
    String.trim(out)
  end

  defp row(fields) do
    f =
      Map.merge(
        %{
          at: "2026-12-05T12:00:00Z",
          kind: "test",
          module: "App.FlakyTest",
          name: @name,
          file: @test_file,
          blob: "-",
          lane: "app",
          seed: "1",
          branch: "other",
          head: "abc1234",
          passes: "1"
        },
        Map.new(fields)
      )

    Enum.map_join(
      ~w(at kind module name file blob lane seed branch head passes)a,
      "\t",
      &Map.fetch!(f, &1)
    ) <> "\n"
  end

  defp ledger(root, rows) do
    path = Catches.path(root, "flakes.tsv")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Enum.join(rows))
    path
  end

  defp check(root, opts) do
    FlakeBudget.check(
      root,
      opts ++ [now: @now, branch: "mine", off: false, quarantined: fn _, _ -> false end]
    )
  end

  @tag subject: "testing/FR-916/S1"
  test "testing/FR-916/S1 a push that touches a twice-flaky test fails", %{root: root, blob: blob} do
    ledger(root, [row(blob: blob, seed: "11"), row(blob: blob, seed: "22")])

    assert {[line], []} =
             check(root,
               gate: :prepush,
               changed: ["lib/dep.ex"],
               closure: fn @test_file -> ["lib/dep.ex"] end
             )

    assert line =~ @name
    assert line =~ "seed 11"
    assert line =~ "seed 22"
    assert line =~ "fix the test"
    assert line =~ "quarantine it with an owner and a date"
  end

  @tag subject: "testing/FR-916/S2"
  test "testing/FR-916/S2 an unrelated push only reports", %{root: root, blob: blob} do
    ledger(root, [row(blob: blob, seed: "11"), row(blob: blob, seed: "22")])

    assert {[], [line]} =
             check(root, gate: :prepush, changed: ["lib/other.ex"], closure: fn _ -> [] end)

    assert line =~ @name
  end

  @tag subject: "testing/FR-916/S2"
  test "testing/FR-916/S2 rows from the pushing branch fail the push", %{root: root, blob: blob} do
    ledger(root, [row(blob: blob, branch: "mine"), row(blob: blob, branch: "mine", seed: "2")])

    assert {[_], []} =
             check(root, gate: :prepush, changed: ["lib/other.ex"], closure: fn _ -> [] end)
  end

  @tag subject: "testing/FR-916/S3"
  test "testing/FR-916/S3 a change to the file clears the count", %{root: root} do
    ledger(root, [row(blob: "0000", seed: "11"), row(blob: "0000", seed: "22")])

    assert {[], []} = check(root, gate: :prepush, changed: [@test_file], closure: fn _ -> [] end)
  end

  @tag subject: "testing/FR-916/S4"
  test "testing/FR-916/S4 precommit only reports", %{root: root, blob: blob} do
    ledger(root, [row(blob: blob, seed: "11"), row(blob: blob, seed: "22")])

    assert {[], [line]} =
             check(root, gate: :precommit, changed: [@test_file], closure: fn _ -> [] end)

    assert line =~ @name
  end

  @tag subject: "testing/FR-916/S5"
  test "testing/FR-916/S5 a lane-wide burst charges no test", %{root: root, blob: blob} do
    burst = fn seed ->
      for n <- 1..5, do: row(blob: blob, seed: seed, name: "test t#{n}", passes: "5")
    end

    ledger(root, burst.("1") ++ burst.("2"))

    assert {[], lines} =
             check(root, gate: :prepush, changed: [@test_file], closure: fn _ -> [] end)

    assert Enum.count(lines, &(&1 =~ "lane-wide burst")) == 2
    refute Enum.any?(lines, &(&1 =~ "fix the test"))
  end

  @tag subject: "testing/FR-916/S6"
  test "testing/FR-916/S6 a push that touches a worker leaving unattributed jobs fails", %{
    root: root,
    worker_blob: blob
  } do
    unattributed =
      &row(
        kind: "unattributed",
        module: "App.Worker",
        name: "-",
        file: @worker_file,
        blob: blob,
        seed: &1,
        passes: "0"
      )

    ledger(root, [unattributed.("1"), unattributed.("2")])

    assert {[line], []} =
             check(root, gate: :prepush, changed: [@worker_file], closure: fn _ -> [] end)

    assert line =~ "App.Worker"
    assert line =~ "Lagrange.Owner.carry/0"
  end

  test "testing/FR-916 rows older than 14 days leave the file and count for nothing", %{
    root: root,
    blob: blob
  } do
    old = "2026-11-01T12:00:00Z"

    path =
      ledger(root, [
        row(blob: blob, at: old),
        row(blob: blob, at: old, seed: "2"),
        row(blob: blob)
      ])

    assert {[], []} = check(root, gate: :prepush, changed: [@test_file], closure: fn _ -> [] end)
    assert path |> File.read!() |> String.split("\n", trim: true) |> length() == 1
  end

  test "testing/FR-916 GATEHOUSE_FLAKE_BUDGET=off turns failures into reports", %{
    root: root,
    blob: blob
  } do
    ledger(root, [row(blob: blob), row(blob: blob, seed: "2")])

    assert {[], [_]} =
             check(root,
               gate: :prepush,
               off: true,
               changed: [@test_file],
               closure: fn _ -> [] end
             )
  end

  test "testing/FR-916 the quarantine step carries the budget into its failures", %{
    root: root,
    blob: blob
  } do
    ledger(root, [row(blob: blob), row(blob: blob, seed: "2")])

    flake = [
      now: @now,
      branch: "mine",
      off: false,
      changed: [@test_file],
      closure: fn _ -> [] end,
      quarantined: fn _, _ -> false end
    ]

    assert {[_], _} = Gatehouse.Tests.Quarantine.main(root, gate: :prepush, flake: flake)
    assert {[], [_ | _]} = Gatehouse.Tests.Quarantine.main(root, gate: :precommit, flake: flake)
  end

  test "testing/FR-916 a quarantined test is not charged", %{root: root, blob: blob} do
    ledger(root, [row(blob: blob), row(blob: blob, seed: "2")])

    assert {[], []} =
             check(root,
               gate: :prepush,
               changed: [@test_file],
               closure: fn _ -> [] end,
               quarantined: fn @test_file, @name -> true end
             )
  end
end
