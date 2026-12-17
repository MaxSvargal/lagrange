defmodule Gatehouse.Mutation.ScopeTest do
  @moduledoc """
  `verification/FR-021/S1` -- by default, only functions changed against the base are mutated.
  `verification/FR-021/S2` -- a named function, module or file is mutated whole.
  `verification/FR-021/S3` -- no change against the base, no mutant.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.MutationFixture, as: Fixture

  setup do
    root = Fixture.write!("scope")
    on_exit(fn -> File.rm_rf!(root) end)
    %{root: root}
  end

  defp plan(root, opts), do: Gatehouse.Mutation.plan(root, Fixture.opts(opts))

  @tag subject: "verification/FR-021/an-edit-to-one-function-mutates"

  test "an edit to one function mutates that function and no other", %{root: root} do
    Fixture.edit!(root, Fixture.limits_path(), "n > 100", "n > 99")

    mutants = plan(root, base: "HEAD")

    assert mutants != []
    assert Enum.all?(mutants, &(&1.file == Fixture.limits_path()))
    assert Enum.all?(mutants, &(&1.module == Demo.Limits and &1.function == {:label, 1}))
  end

  test "an empty explicit scope never selects unrelated edits", %{root: root} do
    Fixture.edit!(root, Fixture.limits_path(), "n > 100", "n > 99")
    File.write!(Path.join(root, "empty.exs"), "# no clauses")
    assert plan(root, []) != []
    assert plan(root, module: Demo.Absent) == []
    assert plan(root, function: "Demo.Limits.absent/1") == []
    assert plan(root, file: "empty.exs") == []
    assert plan(root, module: Demo.Absent, base: "HEAD") == plan(root, base: "HEAD")
  end

  @tag subject: "verification/FR-021/a-named-function-module-or-file"

  test "a named function, module or file is mutated whatever the diff says", %{root: root} do
    by_function = plan(root, function: "Demo.Limits.adult?/1")
    assert by_function != []
    assert Enum.all?(by_function, &(&1.function == {:adult?, 1}))

    by_module = plan(root, module: Demo.Shapes)
    assert by_module != []
    assert Enum.all?(by_module, &(&1.module == Demo.Shapes and &1.file == Fixture.shapes_path()))

    by_file = plan(root, file: Fixture.limits_path())
    functions = by_file |> Enum.map(& &1.function) |> Enum.uniq() |> Enum.sort()
    assert functions == [{:adult?, 1}, {:countdown, 1}, {:label, 1}]
  end

  test "required evidence skips only an empty plan, even with a prior report", %{root: root} do
    path = Path.join(root, "existing.json")
    File.write!(path, "prior run")
    Gatehouse.Mutation.CLI.main(["--require-score", "--base", "HEAD", "--report-to", path], root)
    assert_received {:mix_shell, :info, ["skipped: nothing in scope"]}
    assert File.read!(path) == "prior run"

    assert_raise Mix.Error, ~r/dry-run/, fn ->
      Gatehouse.Mutation.CLI.main(["--require-score", "--dry-run"], root)
    end
  end

  test "a nonempty plan requires a current report with a score, including zero", %{root: root} do
    path = Path.join(root, "score.json")

    run = fn runner ->
      Gatehouse.Mutation.run(root,
        file: Fixture.limits_path(),
        require_score: true,
        report: path,
        runner: runner
      )
    end

    run.(fn plan, _, _ -> Enum.map(plan, &%{&1 | outcome: :survived}) end)
    report = JSON.decode!(File.read!(path))
    assert report["modules"]["Demo.Limits"]["score"] == 0.0

    for outcome <- [:invalid, :not_run, :missing] do
      assert_raise Mix.Error, ~r/no score/, fn ->
        run.(fn plan, _, _ ->
          if outcome == :missing, do: [], else: Enum.map(plan, &%{&1 | outcome: outcome})
        end)
      end
    end

    assert_raise Mix.Error, ~r/report/, fn ->
      Gatehouse.Mutation.Report.require_score!(Path.join(root, "missing.json"), report)
    end

    assert_raise Mix.Error, ~r/report/, fn ->
      Gatehouse.Mutation.Report.require_score!(path, report)
    end
  end

  @tag subject: "verification/FR-021/a-tree-with-no-change-against"

  test "a tree with no change against its base has no mutant", %{root: root} do
    assert plan(root, base: "HEAD") == []
  end
end

defmodule Gatehouse.Mutation.OperatorsTest do
  @moduledoc """
  `verification/FR-022/S1` -- each operator mutates the construct it names.
  `verification/FR-022/S2` -- each mutant names its line and the code before and after.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.MutationFixture, as: Fixture

  setup do
    root = Fixture.write!("operators")
    on_exit(fn -> File.rm_rf!(root) end)
    %{mutants: Gatehouse.Mutation.plan(root, Fixture.opts(module: Demo.Shapes)), root: root}
  end

  @expected [
    {{:compare, 2}, :comparison},
    {{:add, 2}, :arithmetic},
    {{:both, 2}, :boolean},
    {{:positive, 1}, :guard},
    {{:fetch, 1}, :tag_swap},
    {{:shout, 1}, :pipe_stage},
    {{:limit, 0}, :literal},
    {{:pick, 1}, :branch}
  ]

  defp operators(mutants, function) do
    mutants |> Enum.filter(&(&1.function == function)) |> Enum.map(& &1.operator) |> MapSet.new()
  end

  @tag subject: "verification/FR-022/every-operator-mutates-the-construct-it"

  test "every operator mutates the construct it names", %{mutants: mutants} do
    for {function, operator} <- @expected do
      found = operators(mutants, function)

      assert operator in found,
             "#{inspect(function)} has a #{operator} mutant; got #{inspect(MapSet.to_list(found))}"

      assert :default_return in found, "#{inspect(function)} has a default_return mutant"
    end
  end

  @tag subject: "verification/FR-022/a-mutant-names-its-line-and"

  test "a mutant names its line and the code it replaced and put in", %{
    mutants: mutants,
    root: root
  } do
    assert mutants != []

    for m <- mutants do
      assert is_integer(m.line) and m.line > 0
      assert is_binary(m.from) and is_binary(m.to) and m.from != m.to
      assert is_binary(m.id) and m.id != ""
    end

    assert mutants |> Enum.map(& &1.id) |> Enum.uniq() |> length() == length(mutants)

    [tag] = Enum.filter(mutants, &(&1.function == {:fetch, 1} and &1.operator == :tag_swap))
    assert tag.from =~ ":ok" and tag.to =~ ":error"
    assert tag.line == Fixture.line_of(root, Fixture.shapes_path(), "def fetch")

    stages = Enum.filter(mutants, &(&1.function == {:shout, 1} and &1.operator == :pipe_stage))

    assert Enum.any?(stages, &(&1.to =~ "String.upcase" and not (&1.to =~ "String.trim")))
    assert Enum.any?(stages, &(&1.to =~ "String.trim" and not (&1.to =~ "String.upcase")))
  end
end

defmodule Gatehouse.Mutation.RunTest do
  @moduledoc """
  `verification/FR-023/S1` -- a mutant of a tested comparison is killed, by a named test.
  `verification/FR-023/S2` -- a mutant that never finishes is stopped at the timeout.
  `verification/FR-023/S3` -- a mutant no test loads is reported uncovered, not run.
  `verification/FR-024/S1` -- a survivor is reported with file:line, operator and function.
  `verification/FR-027/S1` -- the report holds each module's counts and score.
  `verification/FR-027/S2` -- a report is written only when asked for.
  `verification/FR-028/S1` -- a run leaves the source tree as it found it.

  One run of `Demo.Limits` (`testing/FR-052`) serves every case.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.MutationFixture, as: Fixture

  @moduletag timeout: 300_000
  @moduletag slow: "one run of the fixture project's suite per mutant of Demo.Limits"

  setup_all do
    root = Fixture.write!("run")

    report =
      Path.join(System.tmp_dir!(), "mutate-report-#{System.unique_integer([:positive])}.json")

    on_exit(fn -> File.rm_rf!(root) end)
    on_exit(fn -> File.rm(report) end)

    source = File.read!(Path.join(root, Fixture.limits_path()))
    status = Fixture.git!(root, ["status", "--porcelain"])

    mutants =
      Gatehouse.Mutation.run(
        root,
        Fixture.opts(file: Fixture.limits_path(), timeout: 10_000, report: report)
      )

    %{
      root: root,
      mutants: mutants,
      report: report,
      source_after: File.read!(Path.join(root, Fixture.limits_path())) == source,
      status_after: Fixture.git!(root, ["status", "--porcelain"]) == status,
      killed:
        Enum.find(
          mutants,
          &(of?(&1, :adult?) and &1.operator == :comparison and &1.outcome == :killed)
        ),
      survivor:
        Enum.find(
          mutants,
          &(of?(&1, :label) and &1.operator == :comparison and &1.outcome == :survived)
        )
    }
  end

  defp of?(mutant, name), do: match?({^name, _}, mutant.function)

  defp shell_lines do
    receive do
      {:mix_shell, :info, [line]} -> [line | shell_lines()]
    after
      0 -> []
    end
  end

  defp mutate(root, argv) do
    Gatehouse.Mutation.CLI.main(argv, root)
  end

  @tag subject: "verification/FR-023/flipping-a-tested-comparison-is-killed"

  test "flipping a tested comparison is killed by the test that checks it", ctx do
    [flip] =
      Enum.filter(
        ctx.mutants,
        &(of?(&1, :adult?) and &1.operator == :comparison and &1.from =~ ">=" and &1.to =~ ">")
      )

    assert flip.outcome == :killed
    assert flip.tests == [Fixture.test_path()]
    assert flip.caught_by.file == Fixture.test_path()

    assert flip.caught_by.line ==
             Fixture.line_of(ctx.root, Fixture.test_path(), "eighteen is adult")

    assert flip.caught_by.test =~ "eighteen is adult and seventeen is not"
  end

  @tag subject: "verification/FR-023/a-mutant-that-loops-forever-is"

  test "a mutant that loops forever is stopped and counted as a timeout", ctx do
    assert Enum.any?(
             ctx.mutants,
             &(of?(&1, :countdown) and &1.operator == :arithmetic and &1.outcome == :timeout)
           )
  end

  @tag subject: "verification/FR-023/a-module-no-test-loads-has"

  test "a module no test loads has every mutant uncovered and runs no test", ctx do
    mutate(ctx.root, ["--module", "Demo.Shapes"])

    lines = shell_lines()
    assert Enum.any?(lines, &(&1 =~ ~r/^\d+ mutants: \d+ uncovered$/)), inspect(lines)
    refute Enum.any?(lines, &(&1 =~ ~r/killed|survived|timeout/))
  end

  @tag subject: "verification/FR-024/a-mutant-of-an-untested-branch"

  test "a mutant of an untested branch survives and is reported with its place", ctx do
    line = Fixture.line_of(ctx.root, Fixture.limits_path(), "n > 100")

    [survivor] =
      Enum.filter(ctx.mutants, &(&1.operator == :comparison and &1.line == line))

    assert survivor.outcome == :survived
    assert survivor.caught_by == nil
    assert survivor in Gatehouse.Mutation.survivors(ctx.mutants)

    refute Enum.any?(
             Gatehouse.Mutation.survivors(ctx.mutants),
             &(&1.outcome in [:killed, :timeout])
           )

    report = Gatehouse.Mutation.format(survivor)
    assert report =~ "#{Fixture.limits_path()}:#{line}"
    assert report =~ "comparison"
    assert report =~ "Demo.Limits.label/1"
  end

  @tag subject: "verification/FR-028/a-run-leaves-every-source-file"

  test "a run leaves every source file and the git status as they were", ctx do
    assert Enum.any?(ctx.mutants, &(&1.outcome == :killed))
    assert ctx.source_after
    assert ctx.status_after
  end

  @tag subject: "verification/FR-027/the-report-counts-each-outcome-per"

  test "the report counts each outcome per module and scores caught over scored", ctx do
    count = fn outcome -> Enum.count(ctx.mutants, &(&1.outcome == outcome)) end
    %{"modules" => %{"Demo.Limits" => row}} = ctx.report |> File.read!() |> JSON.decode!()

    for outcome <- ~w(killed timeout survived uncovered invalid)a do
      assert row[Atom.to_string(outcome)] == count.(outcome), "#{outcome} count"
    end

    caught = count.(:killed) + count.(:timeout)
    scored = caught + count.(:survived) + count.(:uncovered)
    assert caught > 0 and count.(:survived) > 0
    assert_in_delta row["score"], caught / scored, 0.0001

    uncovered = %{"killed" => 1, "timeout" => 1, "survived" => 0, "uncovered" => 2}

    assert Gatehouse.Mutation.Report.score(uncovered) == 0.5,
           "uncovered mutants score as not caught"
  end

  @tag subject: "verification/FR-027/a-run-writes-the-default-report"

  test "a run writes the default report only when asked", _ctx do
    root = Fixture.write!("report")
    on_exit(fn -> File.rm_rf!(root) end)
    default = Path.join(root, "_build/mutation/report.json")

    mutate(root, ["--module", "Demo.Shapes"])
    refute File.exists?(default)

    mutate(root, ["--module", "Demo.Shapes", "--report"])
    assert %{"modules" => %{"Demo.Shapes" => _}} = default |> File.read!() |> JSON.decode!()
  end
end

defmodule Gatehouse.Mutation.NestedAppTest do
  use ExUnit.Case, async: true

  alias Gatehouse.MutationFixture, as: Fixture

  @moduletag timeout: 300_000
  @moduletag slow: "two runs of a nested app's suite"

  @inner "apps/inner/lib/inner.ex"

  test "an app with no deps of its own runs on the root's, whatever MIX_DEPS_PATH says" do
    root = Fixture.write!("nested")
    on_exit(fn -> File.rm_rf!(root) end)
    File.mkdir_p!(Path.join(root, "deps"))
    File.write!(Path.join(root, "deps/.root"), "")

    files = %{
      ".gatehouse.exs" => """
      [
        tests: [sources: ["apps/*/lib/**/*.ex"], tests: ["apps/*/test/**/*_test.exs"],
                globals: ["mix.lock"], app_depth: 2],
        mutation: [sources: ["apps/*/lib/**/*.ex"]]
      ]
      """,
      "apps/inner/mix.exs" => """
      defmodule Inner.MixProject do
        use Mix.Project
        def project, do: [app: :inner, version: "0.1.0", deps: []]
      end
      """,
      @inner => "defmodule Inner do\n  def answer, do: 42\nend\n",
      "apps/inner/test/test_helper.exs" => """
      ExUnit.start()
      if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
      """,
      "apps/inner/test/inner_test.exs" => """
      defmodule InnerTest do
        use ExUnit.Case
        test "answers", do: assert(Inner.answer() == 42)
        test "resolves deps at the root",
          do: assert(File.regular?(Path.join(Mix.Project.deps_path(), ".root")))
      end
      """
    }

    for {path, body} <- files do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), body)
    end

    for env <- [[], [{"MIX_DEPS_PATH", Path.join(root, "elsewhere")}]] do
      mutants = Gatehouse.Mutation.run(root, Fixture.opts(file: @inner, env: env))

      assert mutants != []
      assert Enum.all?(mutants, &(&1.outcome == :killed)), inspect(Enum.map(mutants, & &1.log))
    end
  end
end

defmodule Gatehouse.Mutation.RecorderTest do
  use ExUnit.Case, async: true

  alias Gatehouse.MutationFixture, as: Fixture
  alias Gatehouse.Mutation.Report

  defmodule Recorder do
    @behaviour Gatehouse.Mutation.Recorder

    @impl true
    def record(report, opts) do
      send(self(), {:recorded, report, opts})
      :ok
    end
  end

  setup do
    root = Fixture.write!("recorder")
    on_exit(fn -> File.rm_rf!(root) end)
    %{root: root}
  end

  test "a recorder flag hands the run and the flags to the configured recorder", %{root: root} do
    File.write!(
      Path.join(root, ".gatehouse.exs"),
      inspect(mutation: [recorder: Recorder])
    )

    argv = ~w(--module Demo.Shapes --record demo/2.1 --mutant some-id)
    Gatehouse.Mutation.CLI.main(argv, root)

    assert_received {:recorded, %Report{root: ^root, mutants: [_ | _] = mutants}, opts}
    assert Enum.all?(mutants, &(&1.outcome == :uncovered))
    assert opts == [record: "demo/2.1", mutant: "some-id"]
  end

  test "no recorder flag records nothing", %{root: root} do
    File.write!(Path.join(root, ".gatehouse.exs"), inspect(mutation: [recorder: Recorder]))
    Gatehouse.Mutation.CLI.main(~w(--module Demo.Shapes), root)
    refute_received {:recorded, _, _}
  end

  test "a recorder flag with no recorder configured is a usage error", %{root: root} do
    assert_raise Mix.Error, ~r/--to-task needs `mutation: \[recorder: \.\.\.\]`/, fn ->
      Gatehouse.Mutation.CLI.main(~w(--module Demo.Shapes --to-task demo), root)
    end
  end
end
