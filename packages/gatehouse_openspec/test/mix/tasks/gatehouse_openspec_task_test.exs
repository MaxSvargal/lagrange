defmodule Mix.Tasks.Gatehouse.Openspec.TaskTest do
  @moduledoc "`coding-loop/FR-1651/S1`: the coder reads its task, not the whole tasks.md."
  use ExUnit.Case, async: false

  alias Gatehouse.OpenSpec.Tasks
  alias Mix.Tasks.Gatehouse.Openspec.Task

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks """
  ## 1. Done

  - [x] 1.1 Write the reader in `lib/a.ex`. Verify `test/a_test.exs`.

  ## 2. Open

  - [ ] 2.1 Build the parent
    - [ ] 2.1.1 Write the writer in `lib/b.ex` and `lib/c.ex`.
      Verify `test/b_test.exs`; cite `coding-loop/FR-12/S1`. {tokens: 30000}
  - [ ] 2.2 Write the docs in `README.md`.
  """

  setup %{tmp_dir: dir} do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    File.mkdir_p!(Path.join(dir, "openspec/changes/c"))
    File.write!(Path.join(dir, "openspec/changes/c/tasks.md"), @tasks)
    Gatehouse.Config.put_scoped(:root, dir)
    :ok
  end

  @tag scenario: "coding-loop/FR-1651/S1"
  test "with no id it prints the first open task without open subtasks, its files and counts" do
    Task.run(["c"])
    assert_received {:mix_shell, :info, [text]}

    assert [head, files, counts] = String.split(text, "\n")
    assert head =~ "task 2.1.1 (open, line 8 of openspec/changes/c/tasks.md): Write the writer"
    assert head =~ "Verify `test/b_test.exs`"
    assert files == "files: lib/b.ex, lib/c.ex, test/b_test.exs"
    assert counts == "3 of 4 numbered tasks open"
    refute text =~ "Write the reader"
    refute text =~ "Write the docs"
  end

  @tag scenario: "coding-loop/FR-1651/S1"
  test "an id prints that task, and a missing one raises" do
    Task.run(["c", "2.2"])
    assert_received {:mix_shell, :info, [text]}
    assert text =~ "task 2.2 (open, line 10"
    assert text =~ "files: README.md"

    assert_raise Mix.Error, ~r/no task 9.9/, fn -> Task.run(["c", "9.9"]) end
  end

  test "paths skip requirement ids and keep each path once" do
    assert Tasks.paths("`lib/a.ex`, `coding-loop/FR-1/S1`, `lib/a.ex` and `mix.exs`") ==
             ["lib/a.ex", "mix.exs"]
  end
end
