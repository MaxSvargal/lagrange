# protects: testing/FR-1345 - prepush reuses a precommit pass on the same
# inputs, and a diff-scoped pass is never reused by a whole-tree run.
defmodule Gatehouse.StepKeyReuseTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, GitFixture, Step, StepKey}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp lane(tmp) do
    main = Path.join(tmp, "main")
    lane = Path.join(tmp, "lane")
    File.mkdir_p!(main)

    GitFixture.repo!(main, %{
      ".gitignore" => "/_build/\n",
      "docs/a.md" => "a\n",
      "lib/a.ex" => "a\n"
    })

    GitFixture.git!(main, ["worktree", "add", "-q", "-b", "lane", lane])
    lane
  end

  defp runs(marker) do
    case File.read(marker) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> length()
      {:error, :enoent} -> 0
    end
  end

  defp prepush(root, steps),
    do:
      Gates.run_with_ledger(steps, Path.join(root, "_build/prepush.passed"), root: root)
      |> Enum.map(&{&1.step.name, &1.status})

  # `body` in `root`, in its own VM, with a `Steps` module whose one step,
  # `docs`, appends to `marker`: the same code for both gates, as in a repository.
  defp vm(root, marker, body) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(root)})

    defmodule Steps do
      def steps(_gate),
        do: [
          %Gatehouse.Step{
            name: "docs",
            paths: ["docs/**"],
            fix: {:edit, "x"},
            run: fn _argv -> File.write!(#{inspect(marker)}, "ran\\n", [:append]) end
          }
        ]
    end

    #{body}
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    System.cmd("elixir", paths ++ ["-e", script],
      cd: root,
      stderr_to_stdout: true,
      env: [{"GATEHOUSE_BASE", nil}, {"GATEHOUSE_ACTOR", nil}]
    )
  end

  @tag scenario: "testing/FR-1345/S1"
  test "prepush reports a step cached on a precommit pass of the same tree", %{tmp_dir: tmp} do
    lane = lane(tmp)
    marker = Path.join(tmp, "marker")
    File.write!(Path.join(lane, "docs/a.md"), "edited\n")
    GitFixture.commit!(lane, "docs")

    assert {_output, 0} = vm(lane, marker, "Gatehouse.Gates.main(:precommit, [gates: Steps], [])")
    assert runs(marker) == 1

    prepush = """
    ledger = Path.join(#{inspect(lane)}, "_build/prepush.passed")
    results = Gatehouse.Gates.run_with_ledger(Steps.steps(:prepush), ledger, root: #{inspect(lane)})
    IO.puts("statuses " <> inspect(Enum.map(results, &{&1.step.name, &1.status})))
    """

    assert {output, 0} = vm(lane, marker, prepush)
    assert output =~ ~s(statuses [{"docs", :cached}])
    assert runs(marker) == 1
  end

  @tag scenario: "testing/FR-1345/S2"
  test "a pass on the diff is not reused by the whole-tree twin", %{tmp_dir: tmp} do
    lane = lane(tmp)
    marker = Path.join(tmp, "marker")

    step = %Step{
      name: "scoped",
      scope: "docs",
      fix: {:edit, "x"},
      run: fn _argv ->
        File.write!(marker, "ran\n", [:append])

        if File.read!(Path.join(lane, "lib/a.ex")) =~ "broken",
          do: {:error, "lib/a.ex: broken"},
          else: :ok
      end
    }

    File.write!(Path.join(lane, "lib/a.ex"), "broken\n")
    GitFixture.commit!(lane, "outside the diff")

    # The precommit pass on the diff, recorded under the diff scope.
    inputs = %{"scoped" => ""}
    %{"scoped" => diff_key} = StepKey.keys([step], inputs, lane, mode: "diff")
    :ok = StepKey.record(StepKey.store(lane), diff_key, nil)

    assert prepush(lane, [step]) == [{"scoped", :failed}]
    assert runs(marker) == 1
  end

  # The hand-back of `lane` onto `main` after the lane passed `step`, its
  # checks running `step` on the merged worktree as prepush does there.
  defp hand_back(lane, step) do
    test = self()

    checks = fn _argv, dir, _env ->
      send(test, {:merged, prepush(dir, [step])})
      {"", 0}
    end

    Gatehouse.Handback.run(lane,
      base: "main",
      cmd: checks,
      renumber: fn _, _, _ -> :ok end,
      repeat: fn _, _, _ -> :ok end
    )
  end

  # The lane's precommit pass of `step`: its key, and no prepush ledger row
  # the trial worktree could inherit with `_build`.
  defp lane_pass(lane, step),
    do:
      Gates.run_with_ledger([step], Path.join(lane, "_build/precommit.passed"), root: lane)
      |> Enum.map(&{&1.step.name, &1.status})

  defp docs_step(marker),
    do: %Step{
      name: "docs",
      paths: ["docs/**"],
      fix: {:edit, "x"},
      run: fn _argv -> File.write!(marker, "ran\n", [:append]) end
    }

  @tag scenario: "testing/FR-1345/S3"
  test "the hand-back's merged tree reuses the lane's pass on docs", %{tmp_dir: tmp} do
    lane = lane(tmp)
    main = Path.join(tmp, "main")
    marker = Path.join(tmp, "marker")
    step = docs_step(marker)
    File.write!(Path.join(lane, "docs/a.md"), "edited\n")
    GitFixture.commit!(lane, "docs")
    assert lane_pass(lane, step) == [{"docs", :ok}]

    File.write!(Path.join(main, "lib/b.ex"), "b\n")
    GitFixture.commit!(main, "outside docs")

    assert {:ok, _verdict} = hand_back(lane, step)
    assert_received {:merged, [{"docs", :cached}]}
    assert runs(marker) == 1
  end

  @tag scenario: "testing/FR-1345/S3"
  test "a base that changed docs runs the step on the merged tree", %{tmp_dir: tmp} do
    lane = lane(tmp)
    main = Path.join(tmp, "main")
    marker = Path.join(tmp, "marker")
    step = docs_step(marker)
    File.write!(Path.join(lane, "docs/a.md"), "edited\n")
    GitFixture.commit!(lane, "docs")
    assert lane_pass(lane, step) == [{"docs", :ok}]

    File.write!(Path.join(main, "docs/b.md"), "b\n")
    GitFixture.commit!(main, "inside docs")

    assert {:ok, _verdict} = hand_back(lane, step)
    assert_received {:merged, [{"docs", :ok}]}
    assert runs(marker) == 2
  end
end
