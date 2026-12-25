defmodule Ops.OpenspecCheckVerdictTest do
  @moduledoc "`mix openspec.check` returns at once on a tree it passed; `--all` and `mix prepush --all` run every check (`testing/FR-1172`)."
  use ExUnit.Case, async: false

  alias Gatehouse.Verdicts
  alias Mix.Tasks.Openspec.Check

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: repo} do
    # The messages this module asserts come from the process shell; a neighbour
    # module that ends on another shell must not leave it here.
    previous = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(previous) end)
    put(repo, ".gitignore", "_build/\n")
    put(repo, "openspec/changes/mine/.openspec.yaml", "status: draft\n")
    put(repo, "openspec/changes/mine/tasks.md", "- [ ] 1.1 a task\n")
    put(repo, "openspec/changes/other/.openspec.yaml", "status: draft\n")
    put(repo, "openspec/changes/other/proposal.md", "x\n")
    git(repo, ~w(init -q -b main))
    commit(repo)
    git(repo, ~w(checkout -q -b lane))
    put(repo, "openspec/changes/mine/tasks.md", "- [ ] 1.1 a task, reworded\n")
    commit(repo)
    :ok
  end

  defp put(repo, rel, text) do
    path = Path.join(repo, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  defp git(repo, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | args],
        cd: repo,
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  defp commit(repo) do
    git(repo, ~w(add -A))
    git(repo, ~w(commit -q -m c))
  end

  defp counting(fail? \\ false) do
    test = self()

    run = fn _argv ->
      send(test, :ran)
      if fail?, do: {:error, "broken"}, else: :ok
    end

    [%Gatehouse.Step{name: "count", run: run, fix: {:edit, "x"}}]
  end

  defp ran? do
    receive do
      :ran -> true
    after
      0 -> false
    end
  end

  defp verdict(repo, status, base, actor \\ to_string(Gatehouse.Actor.current())) do
    tree = Gatehouse.Gates.tree_hash(repo)

    row = %{
      tree: tree,
      gate: "openspec.check",
      status: status,
      base: base,
      actor: actor,
      source: "build"
    }

    :ok = Verdicts.record(repo, row)
  end

  defp fork(repo), do: git(repo, ~w(merge-base main HEAD))

  @tag scenario: "testing/FR-1172/S1"
  test "testing/FR-1172/S1 a second run on the same tree runs nothing", %{tmp_dir: repo} do
    Check.check(counting(), repo, source: "build")
    assert ran?()
    assert [%{"status" => "ok"}] = Verdicts.all(repo)

    Check.check(counting(), repo, source: "build")
    refute ran?()
    assert_received {:mix_shell, :info, ["openspec.check: passed on tree " <> rest]}
    assert rest =~ "nothing to rerun"
  end

  @tag scenario: "testing/FR-1172/S2"
  test "testing/FR-1172/S2 an edit, --all, a red verdict, another fork or actor runs every check",
       %{tmp_dir: repo} do
    Check.check(counting(), repo, source: "build")
    assert ran?()

    Check.check(counting(), repo, all: true, source: "build")
    assert ran?()

    put(repo, "openspec/changes/mine/tasks.md", "- [ ] 1.1 a task, edited\n")
    Check.check(counting(), repo, source: "build")
    assert ran?()

    verdict(repo, "failed", fork(repo))
    Check.check(counting(), repo, source: "build")
    assert ran?()

    verdict(repo, "ok", String.duplicate("0", 40))
    Check.check(counting(), repo, source: "build")
    assert ran?()

    verdict(repo, "ok", fork(repo), "someone else")
    Check.check(counting(), repo, source: "build")
    assert ran?()

    Check.check(counting(), repo, source: "another build")
    assert ran?()
    Check.check(counting(), repo, source: "another build")
    refute ran?()
  end

  @tag scenario: "testing/FR-1172/S2"
  test "testing/FR-1172/S2 the check build's key changes with any of its modules",
       %{tmp_dir: dir} do
    ebin = Path.join(dir, "ebin")
    File.mkdir_p!(ebin)
    File.write!(Path.join(ebin, "Elixir.A.beam"), "a")
    File.write!(Path.join(ebin, "Elixir.B.beam"), "b")
    before = Check.source([ebin])

    assert Check.source([ebin]) == before
    File.write!(Path.join(ebin, "Elixir.B.beam"), "b2")
    refute Check.source([ebin]) == before
    File.write!(Path.join(ebin, "Elixir.B.beam"), "b")
    File.write!(Path.join(ebin, "Elixir.C.beam"), "")
    refute Check.source([ebin]) == before
  end

  @tag scenario: "testing/FR-1172/S2"
  test "testing/FR-1172/S2 a failed run appends no verdict", %{tmp_dir: repo} do
    assert_raise Mix.Error, fn -> Check.check(counting(true), repo, source: "build") end
    assert ran?()
    assert Verdicts.all(repo) == []
  end

  @tag scenario: "testing/FR-1172/S3"
  test "testing/FR-1172/S3 a broken change outside the diff fails under --all and prepush --all",
       %{tmp_dir: repo} do
    git(repo, ~w(checkout -q main))
    put(repo, "openspec/changes/other/notes.ex", "x\n")
    commit(repo)
    git(repo, ~w(checkout -q lane))
    git(repo, ~w(merge -q --no-edit main))
    verdict(repo, "ok", fork(repo))

    Gatehouse.Config.with_override(:root, repo, fn ->
      steps = Enum.filter(Ops.Gates.list(:openspec_check), &(&1.name == "change files"))

      Check.check(steps, repo, source: "build")

      error =
        assert_raise Mix.Error, fn -> Check.check(steps, repo, all: true, source: "build") end

      assert error.message =~ "change files"
      assert_received {:mix_shell, :error, [text]}
      assert text =~ "openspec/changes/other/notes.ex"

      prepush = Enum.find(Ops.Gates.list(:prepush), &(&1.name == "openspec.check"))
      # `mix prepush --all` reaches the step through `GATEHOUSE_ALL`.
      assert prepush.command == "openspec.check"

      Gatehouse.Config.with_override(:env, %{"GATEHOUSE_ALL" => "1"}, fn ->
        assert_raise Mix.Error, fn -> prepush.run.([]) end
      end)
    end)
  end

  defp lessons_step do
    test = self()
    step = Enum.find(Ops.Gates.list(:openspec_check), &(&1.name == "lessons"))

    %{
      step
      | run: fn _argv ->
          send(test, :ran)
          :ok
        end
    }
  end

  defp earlier?(name) do
    receive do
      {:mix_shell, :info, [text]} ->
        Regex.match?(~r/#{name}\s+cached [0-9a-f]{12}/, inspect(text)) or earlier?(name)
    after
      0 -> false
    end
  end

  @tag scenario: "gates/FR-085/S1"
  test "gates/FR-085/S1 a change outside the paths of a step reruns nothing", %{tmp_dir: repo} do
    Check.check([lessons_step()], repo, source: "build")
    assert ran?()

    put(repo, "docs/unrelated.md", "x\n")
    Check.check([lessons_step()], repo, source: "build")
    refute ran?()
    assert earlier?("lessons")
  end

  @tag scenario: "gates/FR-085/S2"
  test "gates/FR-085/S2 a touched path of a step reruns it", %{tmp_dir: repo} do
    Check.check([lessons_step()], repo, source: "build")
    assert ran?()

    put(repo, "openspec/lessons.tsv", "a\tb\n")
    Check.check([lessons_step()], repo, source: "build")
    assert ran?()
  end

  test "gates/FR-085 a check that reads refs, the date or another checkout has no key" do
    steps = Map.new(Ops.Gates.list(:openspec_check), &{&1.name, &1})

    for name <- ["consumers", "unreserved ids", "bookkeeping.debt", "bookkeeping.raises"] do
      assert is_binary(steps[name].whole)
      assert steps[name].paths == nil
    end
  end
end
