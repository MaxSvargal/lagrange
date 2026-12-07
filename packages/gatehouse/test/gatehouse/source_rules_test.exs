defmodule Gatehouse.SourceRulesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules

  defmodule Rules do
    @behaviour Gatehouse.SourceRules
    import Gatehouse.SourceRules

    def rules do
      [
        forbids("no_sleep", "lib/**/*.ex", text("Process.sleep("), "use a message, not a sleep"),
        rule("reported", fn _root -> [%{file: "x.ex", line: 1, message: "m", report: true}] end)
      ]
    end
  end

  defmodule Greedy do
    @behaviour Gatehouse.SourceRules
    import Gatehouse.SourceRules

    def rules do
      [
        rule("greedy", fn _root -> Enum.to_list(1..20_000_000) && [] end),
        rule("modest", fn _root -> [%{file: "y.ex", line: 2, message: "m"}] end)
      ]
    end
  end

  defmodule Listed do
    @behaviour Gatehouse.SourceRules
    import Gatehouse.SourceRules

    def rules do
      [
        rule("listed", fn root ->
          for file <- listed(root, "**/*.ex"), do: %{file: file, line: 1, message: "m"}
        end)
      ]
    end
  end

  defmodule Naps do
    def rules,
      do: [
        %{name: :nap, trees: :tests, instead: "Kit.wait/1", hint: "on the event", anchor: "wait"}
      ]

    def findings(source, names \\ [:nap]) do
      for {text, n} <- source |> String.split("\n") |> Enum.with_index(1),
          :nap in names,
          text =~ "Nap.take(",
          do: %{rule: :nap, line: n}
    end

    def added_lines(_diff), do: %{}
  end

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp outside_tmp(prefix) do
    dir = Path.join(System.tmp_dir!(), "#{prefix}-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf(dir) end)
    {real, 0} = System.cmd("realpath", [dir])
    String.trim(real)
  end

  defp looping_root(name) do
    dir = outside_tmp(name)
    put(dir, "packages/x/lib/a.ex", "defmodule A, do: nil")
    put(dir, "packages/x/lib/.hidden/b.ex", "")
    File.mkdir_p!(Path.join(dir, "packages/x/tmp"))
    File.ln_s!(dir, Path.join(dir, "packages/x/tmp/loop"))
    dir
  end

  defp registered(dir) do
    dir
    |> Gatehouse.Registries.Source.files(["packages/**/*.ex"])
    |> Enum.map(&elem(&1, 0))
  end

  describe "the walk" do
    @tag scenario: "verification/FR-901/S1"
    test "a looping link back to the root does not stall either scan" do
      dir = looping_root("walk")

      # A walk that followed the link would list the root again under
      # `tmp/loop/`, so the listing itself is the oracle; a walk that loops
      # forever meets the test's timeout. The wall time is the benchmark's.
      assert SourceRules.files(dir, "packages/**/*.ex") == ["packages/x/lib/a.ex"]
      assert registered(dir) == ["packages/x/lib/a.ex"]
    end

    # A wall-clock bound in a unit test grades the machine's load, not the
    # walk: on a loaded machine this took 1.7 s (MEASURED 2026-11-05). The
    # benchmark tier holds it; `mix test.live` runs it.
    @tag :benchmark
    @tag subject: "Gatehouse.SourceRules.files/2/looping-link-under-a-second"
    test "both scans of a looping root finish in under a second" do
      dir = looping_root("walk-bench")

      {micros, _listed} =
        :timer.tc(fn -> {SourceRules.files(dir, "packages/**/*.ex"), registered(dir)} end)

      assert micros < 1_000_000
    end

    @tag subject: "Gatehouse.SourceRules.listed/2/in-a-checkout"
    test "listed/2 in a checkout keeps what is a regular file on disk, tracked or new, and not ignored" do
      dir = outside_tmp("listed-git")

      for rel <- ~w(lib/keep.ex lib/gone.ex lib/to_dir.ex lib/to_link.ex),
          do: put(dir, rel, "x")

      File.ln_s!("keep.ex", Path.join(dir, "lib/link.ex"))
      File.ln_s!("lib", Path.join(dir, "dir_link.ex"))
      git = fn args -> {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true) end
      git.(~w(init -b main -q))
      git.(~w(add -A))

      # Changed on disk after staging: the index mode no longer tells.
      File.rm!(Path.join(dir, "lib/gone.ex"))
      File.rm!(Path.join(dir, "lib/to_dir.ex"))
      put(dir, "lib/to_dir.ex/inner.txt", "")
      File.rm!(Path.join(dir, "lib/to_link.ex"))
      File.ln_s!("keep.ex", Path.join(dir, "lib/to_link.ex"))
      put(dir, "lib/new.ex", "")
      put(dir, "lib/ignored.ex", "")
      put(dir, ".gitignore", "/lib/ignored.ex\n")

      assert SourceRules.listed(dir, "**/*.ex") ==
               ~w(lib/keep.ex lib/link.ex lib/new.ex lib/to_link.ex)
    end

    @tag subject: "Gatehouse.SourceRules.listed/2/literal-base"
    test "listed/2 keeps every match of globs with a literal base, braces and a regex" do
      dir = outside_tmp("listed-base")
      for rel <- ~w(a/x.ex ab/x.ex b/a/x.ex c/y.md), do: put(dir, rel, "")
      {_, 0} = System.cmd("git", ~w(init -b main -q), cd: dir)

      assert SourceRules.listed(dir, "a/**/*.ex") == ~w(a/x.ex)
      assert SourceRules.listed(dir, "a*/x.ex") == ~w(a/x.ex ab/x.ex)
      assert SourceRules.listed(dir, ["{a,b}/**/x.ex", "c/*.md"]) == ~w(a/x.ex b/a/x.ex c/y.md)
      assert SourceRules.listed(dir, [~r{b/.*}, "c/y.md"]) == ~w(b/a/x.ex c/y.md)
    end

    @tag subject: "Gatehouse.SourceRules.listed/2/outside-a-checkout"
    test "listed/2 outside a checkout walks the tree with the same exclusions, not following a link" do
      dir = outside_tmp("listed")
      put(dir, "lib/a.ex", "")
      put(dir, "lib/kit/b.ex", "")
      File.ln_s!(Path.join(dir, "lib"), Path.join(dir, "link"))

      assert [%{file: "lib/a.ex"}] =
               SourceRules.findings([Listed], dir, "listed", exclude: ~r{/kit/})
    end
  end

  describe "the rule kinds" do
    @tag subject: "Gatehouse.SourceRules/only-in-names-stray-when-exact"
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "only_in names a stray and, when exact, a permitted file that stopped matching", %{
      tmp_dir: dir
    } do
      put(dir, "lib/a.ex", "x = Thing.call()")
      put(dir, "lib/b.ex", "x = Thing.call()")
      put(dir, "lib/c.ex", "x = 1")

      rule =
        SourceRules.only_in(
          "r",
          "lib/*.ex",
          SourceRules.text("Thing.call("),
          ["lib/a.ex", "lib/c.ex"],
          "m",
          exact: true
        )

      assert [%{file: "lib/b.ex", line: 1}, %{file: "lib/c.ex", line: nil}] = rule.check.(dir)
    end

    @tag subject: "Gatehouse.SourceRules/requires-counts-missing-file-finding"
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "requires counts, and a missing file is a finding", %{tmp_dir: dir} do
      put(dir, "lib/a.ex", "go()\ngo()")

      assert SourceRules.requires("r", "lib/a.ex", SourceRules.text("go("), "m").check.(dir) == []

      assert [_] =
               SourceRules.requires("r", "lib/a.ex", SourceRules.text("go("), "m", 1).check.(dir)

      assert [_] =
               SourceRules.requires("r", "lib/none.ex", SourceRules.text("go("), "m").check.(dir)
    end

    @tag subject: "Gatehouse.SourceRules/code-1-skips-moduledoc-comments-keeping"
    test "code/1 skips the moduledoc and comments, keeping line numbers" do
      source =
        ~s'defmodule A do\n  @moduledoc """\n  Wax.x\n  """\n  # Wax.y\n  def f, do: Wax.z()\nend\n'

      assert SourceRules.code(SourceRules.re(~r/\bWax\./)).(source) == [6]
    end

    @tag subject: "Gatehouse.SourceRules/ast-1-sees-calls-not-prose"
    test "ast/1 sees calls, not prose" do
      matcher = SourceRules.ast(&match?({{:., _, [{:__aliases__, _, [:Req]}, :get]}, _, _}, &1))

      assert matcher.(~s|@moduledoc "use `Req.get/1`"\nReq.get(url)|) == [2]
      assert matcher.("# Req.get(url)\n:ok") == []
    end

    @tag subject: "Gatehouse.SourceRules/section-3-offsets-its-lines-missing"
    test "section/3 offsets its lines, and a missing marker is a finding" do
      matcher = SourceRules.section("start", "stop", SourceRules.text("bad"))

      assert matcher.("a\nstart\nbad\nstop\nbad") == [3]
      assert matcher.("a\nbad") == [1]
      assert SourceRules.section("start", nil, SourceRules.text("bad")).("start\n\nbad") == [3]
    end

    @tag subject: "Gatehouse.SourceRules/files-2-reaches-sibling-checkout"
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "files/2 names a file a glob reaches beside root with `..`", %{tmp_dir: dir} do
      put(dir, "product/lib/a.ex", "")
      put(dir, "framework/lib/b.ex", "")

      assert SourceRules.files(Path.join(dir, "product"), ["lib/*.ex", "../framework/lib/*.ex"]) ==
               ["../framework/lib/b.ex", "lib/a.ex"]
    end
  end

  describe "running rule modules" do
    @tag scenario: "verification/FR-904/S1"
    test "a rule over its heap cap is a finding naming it and the cap, and the others stand" do
      found = SourceRules.findings([Greedy], System.tmp_dir!(), heap_cap: 50 * 1024 * 1024)

      assert [
               %{rule: "greedy", message: "killed over its heap cap of 50 MB"},
               %{rule: "modest", file: "y.ex"}
             ] = found
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "each finding carries its rule, and excluded paths are not scanned", %{tmp_dir: dir} do
      put(dir, "lib/a.ex", "Process.sleep(1)")
      put(dir, "lib/kit/b.ex", "Process.sleep(1)")

      assert [%{rule: "no_sleep", file: "lib/a.ex"}, %{rule: "no_sleep", file: "lib/kit/b.ex"}, _] =
               SourceRules.findings([Rules], dir)

      assert [%{file: "lib/a.ex"}] =
               SourceRules.findings([Rules], dir, "no_sleep", exclude: ~r{/kit/})

      assert SourceRules.names([Rules]) == ["no_sleep", "reported"]

      counts =
        1..40
        |> Enum.map(fn i ->
          opts = if rem(i, 2) == 0, do: [exclude: ~r{/kit/}], else: []

          Task.async(fn ->
            {opts, length(SourceRules.findings([Rules], dir, "no_sleep", opts))}
          end)
        end)
        |> Task.await_many()

      for {opts, count} <- counts, do: assert(count == if(opts == [], do: 2, else: 1))
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "main raises naming the hard findings, and only prints the reported ones", %{
      tmp_dir: dir
    } do
      put(dir, "lib/a.ex", "Process.sleep(1)")

      error = assert_raise Mix.Error, fn -> SourceRules.main([Rules], dir) end
      assert error.message =~ "source_rules: 1 findings"
      assert error.message =~ "lib/a.ex:1: no_sleep: use a message"
    end
  end

  describe "test hygiene rows" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag scenario: "testing/FR-053/S4"
    test "the ceiling only falls, and a count over its row is reported, not failed", %{
      tmp_dir: dir
    } do
      put(dir, "seams.exs", "%{}")

      put(dir, ".gatehouse.exs", """
      [source_rules: [tests: "pkgs/*/test/**/*.exs", seams: #{inspect(Path.join(dir, "seams.exs"))},
        hygiene: [rows: #{inspect(Naps)}, practices: "doc.md", since: "a-change"]]]
      """)

      put(dir, "pkgs/a/test.ceiling", "hygiene_nap 4\n")
      put(dir, "pkgs/a/test/a_test.exs", "Nap.take(1)\n")
      put(dir, "pkgs/b/test.ceiling", "hygiene_nap 1\n")
      put(dir, "pkgs/b/test/b_test.exs", "Nap.take(1)\nNap.take(2)\n")
      Gatehouse.GitFixture.repo!(dir, %{})

      assert Gatehouse.SourceRules.TestHygiene.lower(dir) == ["pkgs/a/test.ceiling"]
      assert File.read!(Path.join(dir, "pkgs/a/test.ceiling")) == "hygiene_nap 1\n"
      assert File.read!(Path.join(dir, "pkgs/b/test.ceiling")) == "hygiene_nap 1\n"

      assert {:warned, text} =
               SourceRules.main([Gatehouse.SourceRules.TestHygiene], dir, config_root: dir)

      assert text =~ "pkgs/b/test.ceiling: hygiene_ceiling: hygiene_nap 2 > 1"
      refute text =~ "Ratchet-Raise"
    end
  end
end
