defmodule Gatehouse.StepKeyTest do
  @moduledoc "`testing/FR-1186`, `testing/FR-1187`, `testing/FR-1343`: a step is reused across worktrees on the inputs it reads."
  use ExUnit.Case, async: true

  alias Gatehouse.{Catches, Gates, GitFixture, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Two worktrees of one fixture repository: `main`, and `lane` on a branch cut from it.
  defp worktrees(tmp) do
    main = Path.join(tmp, "main")
    lane = Path.join(tmp, "lane")
    File.mkdir_p!(main)

    GitFixture.repo!(main, %{
      ".gitignore" => "/_build/\n",
      "docs/a.md" => "a\n",
      "docs/index.txt" => "ok\n",
      "lib/a.ex" => "a\n"
    })

    GitFixture.git!(main, ["worktree", "add", "-q", "-b", "lane", lane])
    {main, lane}
  end

  defp docs_step(marker, opts \\ []) do
    struct!(
      Step,
      [
        name: "docs",
        paths: ["docs/**/*.md"],
        fix: {:edit, "x"},
        run: fn _argv -> File.write!(marker, "ran\n", [:append]) end
      ] ++ opts
    )
  end

  defp gate(root, steps, opts \\ []),
    do:
      Gates.run_with_ledger(steps, Path.join(root, "_build/prepush.passed"), [root: root] ++ opts)

  defp runs(marker) do
    case File.read(marker) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> length()
      {:error, :enoent} -> 0
    end
  end

  defp statuses(results), do: Enum.map(results, &{&1.step.name, &1.status})

  defp store(root) do
    dir = root |> GitFixture.git!(["rev-parse", "--git-common-dir"]) |> String.trim()
    Path.join(Path.expand(dir, root), "gatehouse-test-steps")
  end

  defp keys(root) do
    case File.ls(store(root)) do
      {:ok, keys} -> keys
      {:error, :enoent} -> []
    end
  end

  defp check_module(body) do
    module = Module.concat(__MODULE__, "Check#{System.unique_integer([:positive])}")
    compile_check(module, body)
  end

  defp compile_check(module, body) do
    :code.purge(module)
    :code.delete(module)
    Code.compile_string("defmodule #{inspect(module)} do\n def body, do: #{inspect(body)}\nend")
    module
  end

  @tag scenario: "testing/FR-1186/S1"
  test "a land tree reuses a lane's pass on the same docs", %{tmp_dir: tmp} do
    {main, lane} = worktrees(tmp)
    marker = Path.join(tmp, "marker")
    step = docs_step(marker)

    assert statuses(gate(main, [step])) == [{"docs", :ok}]
    assert runs(marker) == 1
    assert [_key] = keys(main)

    File.write!(Path.join(lane, "lib/a.ex"), "changed\n")

    assert [%{status: :cached} = result] = gate(lane, [step])
    assert runs(marker) == 1
    assert Gates.summary([result]) =~ ~r/docs\s+cached [0-9a-f]{12}/
  end

  # Each worktree compiles its own copy of the check, and a module that
  # holds its directory (`__DIR__`, a root attribute) compiles to other
  # bytes in each one.
  @tag scenario: "testing/FR-1186/S1"
  test "a check compiled in each worktree from the same source keeps its key", %{tmp_dir: tmp} do
    {main, lane} = worktrees(tmp)
    marker = Path.join(tmp, "marker")
    module = Module.concat(__MODULE__, "RootedCheck#{System.unique_integer([:positive])}")
    source = "defmodule #{inspect(module)} do\n  @root __DIR__\n  def root, do: @root\nend\n"

    compile_in = fn root ->
      path = Path.join(root, "lib/check.ex")
      File.write!(path, source)
      :code.purge(module)
      :code.delete(module)
      Code.compile_file(path)
    end

    compile_in.(main)
    md5 = module.module_info(:md5)
    assert statuses(gate(main, [docs_step(marker, check: module)])) == [{"docs", :ok}]

    compile_in.(lane)
    refute module.module_info(:md5) == md5
    assert statuses(gate(lane, [docs_step(marker, check: module)])) == [{"docs", :cached}]
    assert runs(marker) == 1

    File.write!(Path.join(lane, "lib/check.ex"), String.replace(source, "@root", "@dir"))
    :code.purge(module)
    :code.delete(module)
    Code.compile_file(Path.join(lane, "lib/check.ex"))
    assert statuses(gate(lane, [docs_step(marker, check: module)])) == [{"docs", :ok}]
    assert runs(marker) == 2
  end

  @tag scenario: "testing/FR-1186/S2"
  test "a changed or new matched file reruns the step", %{tmp_dir: tmp} do
    {main, lane} = worktrees(tmp)
    marker = Path.join(tmp, "marker")
    step = docs_step(marker)

    assert statuses(gate(main, [step])) == [{"docs", :ok}]

    File.write!(Path.join(lane, "docs/new.md"), "untracked\n")
    assert statuses(gate(lane, [step])) == [{"docs", :ok}]
    assert runs(marker) == 2

    File.write!(Path.join(lane, "docs/a.md"), "edited\n")
    assert statuses(gate(lane, [step])) == [{"docs", :ok}]
    assert runs(marker) == 3
  end

  @tag scenario: "testing/FR-1186/S3"
  test "a changed inputs string or a rebuilt check reruns the step", %{tmp_dir: tmp} do
    {main, lane} = worktrees(tmp)
    marker = Path.join(tmp, "marker")
    check = check_module("one")

    assert statuses(gate(main, [docs_step(marker, inputs: fn -> "v1" end, check: check)])) ==
             [{"docs", :ok}]

    assert statuses(gate(lane, [docs_step(marker, inputs: fn -> "v2" end, check: check)])) ==
             [{"docs", :ok}]

    assert runs(marker) == 2

    compile_check(check, "two")
    File.write!(Path.join(lane, "lib/a.ex"), "moved\n")

    assert statuses(gate(lane, [docs_step(marker, inputs: fn -> "v1" end, check: check)])) ==
             [{"docs", :ok}]

    assert runs(marker) == 3
  end

  @tag scenario: "testing/FR-1186/S4"
  test "a failure and a full run record nothing", %{tmp_dir: tmp} do
    {main, _lane} = worktrees(tmp)
    marker = Path.join(tmp, "marker")

    broken =
      docs_step(marker,
        run: fn _argv ->
          File.write!(marker, "ran\n", [:append])
          {:error, "docs broken"}
        end
      )

    assert statuses(gate(main, [broken])) == [{"docs", :failed}]
    assert statuses(gate(main, [broken])) == [{"docs", :failed}]
    assert statuses(gate(main, [docs_step(marker)], all: true)) == [{"docs", :ok}]
    assert runs(marker) == 3
    assert keys(main) == []

    File.rm_rf!(Path.join(main, "_build"))
    assert statuses(gate(main, [docs_step(marker)])) == [{"docs", :ok}]
    assert [_key] = keys(main)
    File.rm_rf!(Path.join(main, "_build"))
    assert statuses(gate(main, [docs_step(marker)], all: true)) == [{"docs", :ok}]
    assert runs(marker) == 5
  end

  # `mix precommit` in `root`, in its own VM: the gate exits and reads its
  # root from the config override.
  defp precommit(root, marker, opts \\ "[]") do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(root)})

    defmodule Steps do
      def steps(:precommit),
        do: [
          %Gatehouse.Step{
            name: "docs",
            paths: ["docs/**/*.md"],
            fix: {:edit, "x"},
            run: fn _argv -> File.write!(#{inspect(marker)}, "ran\\n", [:append]) end
          }
        ]
    end

    Gatehouse.Gates.main(:precommit, [gates: Steps], #{opts})
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    System.cmd("elixir", paths ++ ["-e", script],
      cd: root,
      stderr_to_stdout: true,
      env: [{"GATEHOUSE_BASE", nil}]
    )
  end

  @tag scenario: "testing/FR-1186/S5"
  test "a precommit reuses a key", %{tmp_dir: tmp} do
    {_main, lane} = worktrees(tmp)
    marker = Path.join(tmp, "marker")

    File.write!(Path.join(lane, "docs/a.md"), "edited\n")
    GitFixture.commit!(lane, "docs")
    assert {_output, 0} = precommit(lane, marker)
    assert runs(marker) == 1
    assert keys(lane) != []

    File.write!(Path.join(lane, "lib/a.ex"), "changed\n")
    GitFixture.commit!(lane, "lib")
    assert {output, 0} = precommit(lane, marker)
    assert runs(marker) == 1
    assert output =~ ~r/docs\s+cached [0-9a-f]{12}/

    assert {_output, 0} = precommit(lane, marker, "[all: true]")
    assert runs(marker) == 2
  end

  @tag scenario: "testing/FR-1187/S1"
  test "a full run that fails a keyed step drops the key and marks the ledger row", %{
    tmp_dir: tmp
  } do
    {main, lane} = worktrees(tmp)

    reads_index = fn root ->
      struct!(Step,
        name: "docs",
        paths: ["docs/*.md"],
        fix: {:edit, "x"},
        run: fn _argv ->
          if File.read!(Path.join(root, "docs/index.txt")) == "ok\n",
            do: :ok,
            else: {:error, "docs/index.txt is broken"}
        end
      )
    end

    assert statuses(gate(lane, [reads_index.(lane)])) == [{"docs", :ok}]
    assert [_key] = keys(main)

    File.write!(Path.join(main, "docs/index.txt"), "broken\n")
    results = gate(main, [reads_index.(main)], all: true)

    assert statuses(results) == [{"docs", :failed}]
    assert_received {:mix_shell, :error, ["key miss: docs" <> _ = line]}
    assert line =~ "paths:"
    assert keys(main) == []

    Catches.record(main, "prepush", results)
    [row] = main |> Catches.path() |> File.read!() |> String.split("\n", trim: true)
    assert [_time, "prepush", "docs", "failed", _seconds, _head, detail] = String.split(row, "\t")
    assert String.starts_with?(detail, "key miss")
  end

  # The precommit of `testing/FR-1343/S1`: `compile`, a `lib/**` step that
  # needs it, an `openspec/**` step and a step with no `paths:`, each
  # appending its name to `marker` when it runs.
  defp four_steps(marker) do
    run = fn name ->
      "fn _argv -> File.write!(#{inspect(marker)}, #{inspect(name <> "\n")}, [:append]) end"
    end

    """
    [
      %Gatehouse.Step{name: "compile", fix: nil, run: #{run.("compile")}},
      %Gatehouse.Step{name: "lib", paths: ["lib/**"], needs: ["compile"], fix: {:edit, "x"}, run: #{run.("lib")}},
      %Gatehouse.Step{name: "openspec", paths: ["openspec/**"], fix: {:edit, "x"}, run: #{run.("openspec")}},
      %Gatehouse.Step{name: "whole", fix: {:edit, "x"}, run: #{run.("whole")}}
    ]
    """
  end

  # `mix precommit` over the steps `source` evaluates to, in `root` in its own VM.
  defp precommit_steps(root, source, env \\ []) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(root)})

    defmodule Steps do
      def steps(:precommit), do: #{source}
    end

    Gatehouse.Gates.main(:precommit, [gates: Steps], [])
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    System.cmd("elixir", paths ++ ["-e", script],
      cd: root,
      stderr_to_stdout: true,
      env: [{"GATEHOUSE_BASE", nil}, {"GATEHOUSE_ACTOR", nil}] ++ env
    )
  end

  defp ran(marker) do
    case File.read(marker) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, :enoent} -> []
    end
  end

  # A lane whose diff reaches `lib/` and `openspec/`, after a green precommit.
  defp green_lane(tmp) do
    {main, lane} = worktrees(tmp)
    marker = Path.join(tmp, "marker")
    File.mkdir_p!(Path.join(lane, "openspec/changes/a"))
    File.write!(Path.join(lane, "openspec/changes/a/tasks.md"), "- [ ] 1.1 one\n")
    File.write!(Path.join(lane, "lib/a.ex"), "lane\n")
    GitFixture.commit!(lane, "lane")
    assert {_output, 0} = precommit_steps(lane, four_steps(marker))
    assert Enum.sort(ran(marker)) == ~w(compile lib openspec whole)
    File.rm!(marker)
    {main, lane, marker}
  end

  @tag scenario: "testing/FR-1343/S1"
  test "a tasks.md tick runs only the steps that read it", %{tmp_dir: tmp} do
    {_main, lane, marker} = green_lane(tmp)
    File.write!(Path.join(lane, "openspec/changes/a/tasks.md"), "- [x] 1.1 one\n")

    assert {output, 0} = precommit_steps(lane, four_steps(marker))
    assert Enum.sort(ran(marker)) == ~w(openspec whole)
    assert output =~ ~r/lib\s+cached [0-9a-f]{12}/
    assert output =~ ~r/compile\s+unaffected/
  end

  @tag scenario: "testing/FR-1343/S5"
  test "a cached step is a cached ledger row with 0 seconds", %{tmp_dir: tmp} do
    {_main, lane, marker} = green_lane(tmp)
    before = lane |> Catches.path() |> File.read!() |> String.split("\n", trim: true) |> length()
    File.write!(Path.join(lane, "openspec/changes/a/tasks.md"), "- [x] 1.1 one\n")
    assert {_output, 0} = precommit_steps(lane, four_steps(marker))

    rows =
      lane
      |> Catches.path()
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.drop(before)
      |> Enum.map(&String.split(&1, "\t"))
      |> Enum.filter(&match?([_, "precommit", "lib" | _], &1))

    assert [[_time, "precommit", "lib", "cached", "0.0", _head, key]] = rows
    assert key =~ ~r/^[0-9a-f]{12}$/
  end

  @tag scenario: "testing/FR-1343/S2"
  test "a rerun at the same tree in a second worktree runs no check", %{tmp_dir: tmp} do
    {main, lane, marker} = green_lane(tmp)
    other = Path.join(tmp, "other")
    GitFixture.git!(main, ["worktree", "add", "-q", "--detach", other, "lane"])
    # The tree verdict of testing/FR-1113 is shared; without it every key answers.
    File.rm!(Path.join(store(lane) |> Path.dirname(), "gatehouse/verdicts.jsonl"))

    assert {output, 0} = precommit_steps(other, four_steps(marker))
    assert ran(marker) == []
    assert output =~ ~r/whole\s+cached/
    assert output =~ ~r/openspec\s+cached/
  end

  @tag scenario: "testing/FR-1343/S3"
  test "a changed lib file reruns the lib step", %{tmp_dir: tmp} do
    {_main, lane, marker} = green_lane(tmp)
    File.write!(Path.join(lane, "lib/a.ex"), "edited\n")

    assert {_output, 0} = precommit_steps(lane, four_steps(marker))
    assert Enum.sort(ran(marker)) == ~w(compile lib whole)
  end

  @tag scenario: "testing/FR-1343/S3"
  test "a moved base changes a scoped step's key and no other", %{tmp_dir: tmp} do
    {main, lane} = worktrees(tmp)
    scoped = %{docs_step(Path.join(tmp, "m")) | name: "scoped", scope: "docs"}
    plain = docs_step(Path.join(tmp, "m"))

    keys = fn ->
      Gatehouse.StepKey.keys(
        [scoped, plain],
        %{"scoped" => "", "plain" => "", "docs" => ""},
        lane
      )
    end

    first = keys.()

    File.write!(Path.join(main, "README.md"), "base moved\n")
    GitFixture.commit!(main, "base")
    GitFixture.git!(lane, ["merge", "-q", "--no-edit", "main"])
    second = keys.()

    refute first["scoped"] == second["scoped"]
    assert first["docs"] == second["docs"]
  end

  @tag scenario: "testing/FR-1343/S4"
  test "an unreadable store runs every step and passes", %{tmp_dir: tmp} do
    {main, _lane} = worktrees(tmp)
    marker = Path.join(tmp, "marker")

    whole =
      struct!(Step,
        name: "whole",
        fix: {:edit, "x"},
        run: fn _ -> File.write!(marker, "ran\n", [:append]) end
      )

    assert statuses(gate(main, [whole])) == [{"whole", :ok}]
    File.rm_rf!(Path.join(main, "_build"))
    File.chmod!(store(main), 0o000)

    try do
      assert statuses(gate(main, [whole])) == [{"whole", :ok}]
      assert runs(marker) == 2
    after
      File.chmod!(store(main), 0o755)
    end
  end

  @tag scenario: "testing/FR-1343/S6"
  test "a failing step with no paths records no key", %{tmp_dir: tmp} do
    {main, _lane} = worktrees(tmp)
    marker = Path.join(tmp, "marker")

    broken =
      struct!(Step,
        name: "whole",
        fix: {:edit, "x"},
        run: fn _ ->
          File.write!(marker, "ran\n", [:append])
          {:error, "broken"}
        end
      )

    assert statuses(gate(main, [broken])) == [{"whole", :failed}]
    assert statuses(gate(main, [broken])) == [{"whole", :failed}]
    assert runs(marker) == 2
    assert keys(main) == []
  end

  @tag scenario: "testing/FR-1343/S3"
  test "a step with no paths is keyed on the whole tree", %{tmp_dir: tmp} do
    {main, lane} = worktrees(tmp)
    marker = Path.join(tmp, "marker")

    whole =
      struct!(Step,
        name: "whole",
        fix: {:edit, "x"},
        run: fn _ -> File.write!(marker, "ran\n", [:append]) end
      )

    assert statuses(gate(main, [whole])) == [{"whole", :ok}]
    assert statuses(gate(lane, [whole])) == [{"whole", :cached}]
    File.write!(Path.join(lane, "lib/a.ex"), "changed\n")
    assert statuses(gate(lane, [whole])) == [{"whole", :ok}]
    assert runs(marker) == 2
  end

  # The precommit of `gates/FR-030`: `compile`, a planned step reading `lib/**`
  # by content, a step on `test/**`, a step reading `**` by path alone and a
  # step with `tree:`.
  defp declared_steps(marker) do
    run = fn name ->
      "fn _argv -> File.write!(#{inspect(marker)}, #{inspect(name <> "\n")}, [:append]) end"
    end

    """
    [
      %Gatehouse.Step{name: "compile", fix: nil, run: #{run.("compile")}},
      %Gatehouse.Step{name: "reader", needs: ["compile"], plan: fn changed -> if Enum.any?(changed, &String.starts_with?(&1, "lib/")), do: {:run, []}, else: :skip end, reads: [content: ["lib/**"]], fix: {:edit, "x"}, run: #{run.("reader")}},
      %Gatehouse.Step{name: "tests", needs: ["compile"], paths: ["test/**"], fix: {:edit, "x"}, run: #{run.("tests")}},
      %Gatehouse.Step{name: "looker", needs: ["compile"], reads: [paths: ["**"]], fix: {:edit, "x"}, run: #{run.("looker")}},
      %Gatehouse.Step{name: "everything", tree: "reads every text file", fix: {:edit, "x"}, run: #{run.("everything")}}
    ]
    """
  end

  defp declared_lane(tmp) do
    {_main, lane, _marker} = green_lane(tmp)
    marker = Path.join(tmp, "declared")
    # The tree verdict of testing/FR-1113 is shared; without it every key answers.
    File.rm(Path.join(store(lane) |> Path.dirname(), "gatehouse/verdicts.jsonl"))
    assert {_output, 0} = precommit_steps(lane, declared_steps(marker))
    File.rm!(marker)
    {lane, marker}
  end

  @tag scenario: "gates/FR-030/S1"
  test "a tick runs none of the code-only steps", %{tmp_dir: tmp} do
    {lane, marker} = declared_lane(tmp)
    File.write!(Path.join(lane, "openspec/changes/a/tasks.md"), "- [x] 1.1 one\n")

    assert {output, 0} = precommit_steps(lane, declared_steps(marker))
    assert ran(marker) == ["everything"]
    assert output =~ ~r/reader\s+cached/
    assert output =~ ~r/tests\s+(cached|unaffected)/
    assert output =~ ~r/looker\s+cached/
    refute "compile" in ran(marker)
  end

  @tag scenario: "gates/FR-030/S2"
  test "an edit under a content glob reruns that step", %{tmp_dir: tmp} do
    {lane, marker} = declared_lane(tmp)
    File.write!(Path.join(lane, "lib/a.ex"), "edited\n")

    assert {output, 0} = precommit_steps(lane, declared_steps(marker))
    assert Enum.sort(ran(marker)) == ~w(compile everything reader)
    assert output =~ ~r/tests\s+(cached|unaffected)/
    assert output =~ ~r/looker\s+cached/
  end

  @tag scenario: "gates/FR-030/S3"
  test "a path-only glob reruns on a new or removed file and not on an edit", %{tmp_dir: tmp} do
    {lane, marker} = declared_lane(tmp)

    File.write!(Path.join(lane, "lib/new.ex"), "new\n")
    GitFixture.commit!(lane, "add")
    assert {_output, 0} = precommit_steps(lane, declared_steps(marker))
    assert "looker" in ran(marker)

    File.rm!(marker)
    File.rm!(Path.join(lane, "docs/index.txt"))
    assert {_output, 0} = precommit_steps(lane, declared_steps(marker))
    assert "looker" in ran(marker)

    File.rm!(marker)
    File.write!(Path.join(lane, "docs/a.md"), "edited again\n")
    assert {_output, 0} = precommit_steps(lane, declared_steps(marker))
    refute "looker" in ran(marker)
  end

  @tag scenario: "gates/FR-030/S4"
  test "a tree: step reruns on any change", %{tmp_dir: tmp} do
    {lane, marker} = declared_lane(tmp)
    File.write!(Path.join(lane, "openspec/changes/a/tasks.md"), "- [x] 1.1 one\n")

    assert {_output, 0} = precommit_steps(lane, declared_steps(marker))
    assert "everything" in ran(marker)
  end

  @tag scenario: "gates/FR-030/S5"
  test "reads: leaves the diff plan alone", %{tmp_dir: tmp} do
    {_main, lane} = worktrees(tmp)
    marker = Path.join(tmp, "plan")
    File.write!(Path.join(lane, "docs/a.md"), "docs only\n")
    GitFixture.commit!(lane, "docs")

    assert {output, 0} = precommit_steps(lane, declared_steps(marker))
    assert output =~ ~r/reader\s+unaffected/
    refute "reader" in ran(marker)
  end
end
