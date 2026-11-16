defmodule Gatehouse.StepKeyTest do
  @moduledoc "`testing/FR-1186`, `testing/FR-1187`: a step with `paths:` is reused across worktrees on the content it reads."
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

    assert [%{status: :earlier} = result] = gate(lane, [step])
    assert runs(marker) == 1
    assert Gates.summary([result]) =~ ~r/docs\s+passed earlier on its inputs/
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
    assert statuses(gate(lane, [docs_step(marker, check: module)])) == [{"docs", :earlier}]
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
    assert [_key] = keys(lane)

    File.write!(Path.join(lane, "lib/a.ex"), "changed\n")
    GitFixture.commit!(lane, "lib")
    assert {output, 0} = precommit(lane, marker)
    assert runs(marker) == 1
    assert output =~ ~r/docs\s+passed earlier on its inputs/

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
end
