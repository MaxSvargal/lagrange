defmodule Gatehouse.StepsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Finding, Gates, Steps, Table}

  @tag scenario: "testing/FR-1539/S4", tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "credo receives strict plus the planned paths and fails on a finding", %{tmp_dir: dir} do
    step = Steps.step(:credo)
    assert step.scope == "credo"
    assert Gatehouse.Gates.fix_text(step.fix) =~ "mix credo --strict"

    out =
      credo_steps(dir, """
      Gatehouse.Steps.step(:credo).run.(["lib/a.ex"])

      try do
        Gatehouse.Steps.step(:credo).run.(["lib/bad.ex"])
      rescue
        error in Mix.Error -> IO.puts("raised: " <> error.message)
      end
      """)

    assert out =~ ~r/ credo --strict lib\/a\.ex$/m
    assert out =~ "raised: mix credo exited 1"
  end

  @tag scenario: "verification/FR-10636/S1", tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "credo runs in a watched VM of at most 8 schedulers, however it is declared",
       %{tmp_dir: dir} do
    out =
      credo_steps(dir, """
      Gatehouse.Steps.step(:credo).run.([])
      Gatehouse.Steps.step({:credo, {:mix, ["credo", "--strict"]}, []}).run.([])
      Gatehouse.Steps.step(:credo).run.(["lib/a.ex"])
      """)

    line =
      ~r/^\+S 8:8 .*\| do eval --no-compile Gatehouse\.Ceiling\.start\(\) \+ credo --strict( lib\/a\.ex)?$/m

    assert [[_], [_], [_, " lib/a.ex"]] = Regex.scan(line, out), out
  end

  # What `code` prints in a VM of 12 schedulers whose `mix` prints its arguments and fails on lib/bad.ex.
  defp credo_steps(dir, code) do
    mix = Path.join(dir, "mix")

    File.write!(mix, """
    #!/bin/sh
    echo "$ERL_AFLAGS | $*"
    case "$*" in *lib/bad.ex*) exit 1 ;; esac
    """)

    File.chmod!(mix, 0o755)
    pa = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
    code = "{:ok, _} = Application.ensure_all_started(:mix)\n" <> code

    {out, 0} =
      System.cmd(System.find_executable("elixir"), pa ++ ["-e", code],
        env:
          Gatehouse.Tests.ChildEnv.env([
            {"PATH", dir <> ":" <> System.get_env("PATH")},
            {"ERL_AFLAGS", "+S 12:12"}
          ]),
        stderr_to_stdout: true
      )

    out
  end

  @tag scenario: "testing/FR-1539/S5"
  test "credo is opt in" do
    for gate <- [:precommit, :prepush],
        do: refute(:credo in Gatehouse.Preset.steps(:product, gate))
  end

  defmodule Found do
    @moduledoc "Every file holds a sleep."
    @behaviour Gatehouse.Check
    def findings(root),
      do: [
        %Finding{rule: "sleep", file: Path.join(root, "a_test.exs"), line: 3, message: "no sleep"}
      ]
  end

  defmodule Advice do
    @moduledoc "Advice only."
    @behaviour Gatehouse.Check
    def findings(root), do: Found.findings(root)
    def blocking?, do: false
  end

  defmodule Clean do
    @moduledoc "Nothing to find."
    @behaviour Gatehouse.Check
    def findings(_root), do: []
  end

  defmodule Gate do
    @behaviour Gatehouse.Gate
    def steps(:checks), do: Steps.build([{:clean, Clean}])
    def steps(gate), do: Steps.build(Steps.defaults(gate))
    def tables, do: [{:precommit, :steps, "`mix precommit`"}, {:checks, :checks, "`mix checks`"}]
  end

  test "a check the project compiles itself needs compile; a loaded one does not" do
    assert [%{needs: []}] = Steps.build([{:clean, Clean}])
    assert [%{needs: ["compile"]}] = Steps.build([{:own, Gatehouse.StepsTest.NotCompiledYet}])
  end

  test "a blocking check with findings fails, naming each" do
    assert {:failed, text} = Gates.run_check(Found, "/r")
    assert text =~ "/r/a_test.exs:3: sleep: no sleep"
  end

  test "an advising check prints its findings and passes" do
    assert {:ok, text} = Gates.run_check(Advice, "/r")
    assert text =~ "a_test.exs:3"
    assert Gates.run_check(Clean, "/r") == {:ok, ""}
  end

  test "check! raises with a failed check's findings and passes a clean one" do
    assert_raise Mix.Error, ~r/no sleep/, fn -> Gates.check!(Found, "/r") end
    assert Gates.check!(Clean, "/r") == :ok
  end

  test "a keyword gate builds the built-in steps and check pairs in order" do
    steps =
      Gates.steps(:precommit, gates: [precommit: [:compile, :format, :graph, {:hygiene, Advice}]])

    assert Enum.map(steps, & &1.name) == ["compile", "format", "graph", "hygiene", "dead_paths"]
    assert Enum.at(steps, 2).needs == ["compile"]
    assert Enum.at(steps, 1).scope == "format"
    assert Enum.at(steps, 3).checks =~ "Advice"
  end

  test "a product Mix step keeps task arguments and paths, reruns and reports a failure" do
    entry =
      {:catalog, {:mix, ["gatehouse.steps_test.catalog", "--label", "two words"]},
       paths: ["catalog/**"], needs: ["compile"], fix: {:edit, "the catalog"}}

    [step] = Gates.steps(:checks, gates: [checks: [entry]])
    assert step.name == "catalog"
    assert step.needs == ["compile"]
    assert step.paths == ["catalog/**"]
    assert step.fix == {:edit, "the catalog"}
    assert step.run.(["item"]) == ["--label", "two words", "item"]
    assert step.run.([]) == ["--label", "two words"]

    assert [%{status: :failed, message: message}] =
             Gates.run([%{step | needs: [], paths: nil, args: ["--fail"]}])

    assert message =~ "invalid catalog"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a single step reads its fixed arguments from the project file", %{tmp_dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), """
    [gates: [precommit: [{:catalog, {:mix, ["gatehouse.steps_test.catalog", "--fail"]}, []}]]]
    """)

    output =
      ExUnit.CaptureIO.capture_io(fn ->
        assert Gatehouse.StepRun.main(["catalog", "--format", "json"], dir) == 1
      end)

    assert %{"step" => "catalog", "findings" => [%{"blocks" => true, "message" => message}]} =
             JSON.decode!(output)

    assert message =~ "invalid catalog"
  end

  test "a malformed Mix command is refused when the gate is built" do
    assert_raise ArgumentError, ~r/catalog/, fn ->
      Steps.step({:catalog, {:mix, ["catalog.check"]}, check: Clean})
    end

    for cmd <- [[], [""], ["catalog", 42]] do
      assert_raise ArgumentError, ~r/catalog/, fn ->
        Steps.step({:catalog, {:mix, cmd}, []})
      end
    end
  end

  test "with no gates configured, prepush adds the affected tests to precommit's defaults" do
    names = fn gate -> Enum.map(Gates.steps(gate, []), & &1.name) end
    assert names.(:precommit) == ["compile", "deps.unlock", "format", "quarantine", "dead_paths"]

    assert names.(:prepush) ==
             ["compile", "deps.unlock", "format", "quarantine", "test.affected", "dead_paths"]
  end

  test "a gate module's steps and table sections" do
    assert [%{name: "clean"}] = Gates.steps(:checks, gates: Gate)
    sections = Table.sections(Gate)
    table = Table.table(Table.lists(sections, gates: Gate), sections)
    assert table =~ "`mix precommit`:\n\n| Step | Checks | Scope | Needs | Guards | Fix |"

    assert table =~
             "| `format` | the formatter would change nothing | diff |  |  | run `mix format`; `mix fix` runs it |"

    assert table =~
             "\n`mix checks`:\n\n| Check | Fix |\n|---|---|\n| clean | edit each file:line above |\n"
  end

  @tag subject: "verification/FR-079/guards-column"
  test "a step's guards fill its table cell" do
    guarded = %Gatehouse.Step{name: "matrix", run: & &1, fix: {:edit, "x"}, guards: :isolation}
    table = Table.table(%{precommit: [guarded], prepush: []})
    assert table =~ "| `matrix` |  | whole |  | isolation | edit x |"
  end

  test "the tier step holds the product's ceiling file" do
    assert [step, _dead_paths] = Gates.steps(:precommit, gates: [precommit: [:tier]])
    assert step.name == "tier"

    assert step.command ==
             "gatehouse.tier --ceiling openspec/internal-framework-references.ceiling"
  end

  test "an unknown entry fails naming it" do
    assert_raise ArgumentError, ~r/:nope/, fn -> Steps.build([:nope]) end
  end

  test "the static file steps are load-steady, so their red fails without the overload wait" do
    for name <- [:deps_own, :readonly, :alias_check, :shebang_mode, :"deps.unlock"] do
      assert Gatehouse.Step.load(Steps.step(name)) == :steady, "#{name}"
    end
  end
end

defmodule Mix.Tasks.Gatehouse.StepsTest.Catalog do
  @moduledoc false
  use Mix.Task

  @impl true
  def run(args) do
    if "--fail" in args, do: Mix.raise("invalid catalog")
    args
  end
end
