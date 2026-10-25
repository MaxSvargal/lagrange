defmodule Axonn.Promoted.HoldEveryTestTreeToOneHygieneRuleSet.TestHygieneTest do
  @moduledoc """
  Promoted out of the archived change hold-every-test-tree-to-one-hygiene-rule-set.

  `testing/FR-053`: every test tree is held to one hygiene rule set; a hit on
  an added line is refused with its replacement, and existing hits are counted
  under ceiling rows that only fall. Each scenario runs the `source_rules`
  rows over a copy of `contract/fixtures/tree` in its own git repository.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @fixture Path.expand("fixtures/tree", __DIR__)
  @names [
    :sleep,
    :polls,
    :put_env,
    :os_env,
    :process_internals,
    :wall_clock,
    :internet_host,
    :support_require,
    :oban_testing_use,
    :tmp_dir
  ]

  alias Ops.Gates.SourceRules

  setup do
    SourceRules.load()
    :ok
  end

  defp hygiene, do: Module.concat([AxonnGen, TestHygiene])
  defp ops_rows, do: Module.concat([Ops.Gates.SourceRules, TestHygiene])

  defp tree(dir) do
    for source <- Path.wildcard(Path.join(@fixture, "**/*.txt"), match_dot: true) do
      rel = source |> Path.relative_to(@fixture) |> String.replace_suffix(".txt", "")
      put(dir, rel, File.read!(source))
    end

    git(dir, ["init", "--quiet"])
    git(dir, ["add", "."])
    git(dir, ["commit", "--quiet", "-m", "base"])
    dir
  end

  defp git(dir, args) do
    {out, 0} =
      System.cmd(
        "git",
        ["-c", "user.name=contract", "-c", "user.email=contract@example.com" | args],
        cd: dir,
        stderr_to_stdout: true
      )

    out
  end

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(dir, name), do: SourceRules.findings(dir, name)

  defp anchors do
    ~r/\{#([a-z0-9-]+)\}/
    |> Regex.scan(File.read!(Path.join(@root, "docs/agents/testing-practices.md")))
    |> Enum.map(fn [_, anchor] -> anchor end)
  end

  defp change?(name) do
    File.dir?(Path.join(@root, "openspec/changes/#{name}")) or
      Path.wildcard(Path.join(@root, "openspec/changes/archive/*-#{name}")) != []
  end

  describe "the rule set" do
    @describetag scenario: "testing/FR-053/S1"

    test "one table names every rule, its trees, replacement, anchor and change" do
      rows = apply(hygiene(), :rules, [])
      assert Enum.map(rows, & &1.name) == @names

      for row <- rows do
        assert row.trees == :tests or match?({:clock, [_ | _]}, row.trees), inspect(row)
        assert is_binary(row.instead) and row.instead != "", inspect(row)
        assert row.anchor in anchors(), "#{row.name}: no {##{row.anchor}} in the practices doc"
        assert change?(row.since), "#{row.name}: no change #{row.since}"
      end

      assert [%{line: 2, rule: :process_internals}] =
               apply(hygiene(), :findings, ["x = 1\n:dbg.tracer()\n", [:process_internals]])
    end

    @tag subject: "testing/FR-053/S1/no-other-gate-step-defines-any"
    test "no other gate step defines any of them" do
      names = for module <- rule_modules(), rule <- module.rules(), do: rule.name

      for name <- @names,
          do: assert(Enum.count(names, &(&1 == to_string(name))) == 1, "#{name}")

      refute "engine_clock" in names
      refute "view_internals" in names

      refute :sleep in Ops.PackageTests.checks()

      for file <- [
            "ops/lib/package_tests.ex",
            "ops/lib/product_tests.ex",
            "ops/lib/test_put_env.ex"
          ],
          path = Path.join(@root, file),
          File.exists?(path),
          source = File.read!(path),
          marker <- [
            "timer\\.sleep",
            "wait_until",
            "System\\.monotonic_time",
            "[:Application]}, :put_env]",
            "[:put_env, :delete_env]"
          ] do
        refute String.contains?(source, marker), "#{file} still defines #{marker}"
      end
    end
  end

  defp rule_modules do
    Path.join(@root, "ops/lib/gates/source_rules/*.ex")
    |> Path.wildcard()
    |> Enum.map(&Module.concat(SourceRules, Macro.camelize(Path.basename(&1, ".ex"))))
    |> Enum.filter(&Code.ensure_loaded?/1)
  end

  describe "a new hit in a package test" do
    @describetag scenario: "testing/FR-053/S2"

    @tag :tmp_dir
    test "is refused naming the file, the line, the rule, the replacement and the anchor",
         %{tmp_dir: dir} do
      tree(dir)
      rel = "packages/axonn_engine/test/peek_test.exs"

      put(dir, rel, """
      defmodule Axonn.Engine.PeekTest do
        use ExUnit.Case, async: true
        test "peeks", %{pid: pid}, do: assert(:sys.get_state(pid))
      end
      """)

      assert [%{file: ^rel, line: 3, message: message} = finding] =
               findings(dir, "process_internals")

      refute finding[:report]
      assert message =~ "assert_event/2"
      assert message =~ "testing-practices.md#process-internals"
    end
  end

  describe "an existing hit" do
    @describetag scenario: "testing/FR-053/S3"

    @tag :tmp_dir
    test "is counted, not refused", %{tmp_dir: dir} do
      tree(dir)
      rel = "apps/a/test/config_test.exs"
      put(dir, rel, File.read!(Path.join(dir, rel)) <> "\n# touched\n")

      assert findings(dir, "put_env") == []
      refute Enum.any?(findings(dir, "hygiene_ceiling"), &(&1.message =~ "hygiene_put_env"))
    end
  end

  describe "the ceiling" do
    @describetag scenario: "testing/FR-053/S4"

    @tag :tmp_dir
    test "falls by the removed lines under mix fix; a raise is reported naming the row",
         %{tmp_dir: dir} do
      tree(dir)
      helper = "apps/a/test/test_helper.exs"

      put(dir, helper, """
      Code.require_file("support/one.exs", __DIR__)
      Code.require_file("fixtures/shop/mix.exs", __DIR__)
      ExUnit.start()
      """)

      assert [written] = apply(ops_rows(), :lower, [dir])
      assert written == "apps/a/test.ceiling"
      ceiling = File.read!(Path.join(dir, written))
      assert ceiling =~ ~r/^hygiene_support_require 1\b/m
      assert ceiling =~ ~r/^hygiene_put_env 1\b/m

      assert File.read!(Path.join(@root, "ops/lib/gates/runs.ex")) =~ "TestHygiene.lower("

      put(dir, "apps/a/test.ceiling", "hygiene_put_env 1\nhygiene_support_require 0\n")

      assert [%{report: true, message: message}] =
               Enum.filter(findings(dir, "hygiene_ceiling"), &(&1.file =~ "apps/a"))

      assert message =~ "hygiene_support_require 1 > 0"
    end
  end

  describe "an SDK tree" do
    @describetag scenario: "testing/FR-053/S5"

    @tag :tmp_dir
    test "is read, and a new sleep names the event assertion", %{tmp_dir: dir} do
      tree(dir)
      rel = "packages/axonn_gen/test/wait_test.exs"

      put(dir, rel, """
      defmodule AxonnGen.WaitTest do
        use ExUnit.Case, async: true
        test "waits", do: Process.sleep(10)
      end
      """)

      assert [%{file: ^rel, line: 3, message: message}] = findings(dir, "sleep")
      assert message =~ "assert_event/2"
    end
  end

  describe "a clock read" do
    @describetag scenario: "testing/FR-053/S6"

    @tag :tmp_dir
    test "is refused only in a declared clock tree", %{tmp_dir: dir} do
      tree(dir)
      engine = "packages/axonn_engine/lib/axonn/engine/late.ex"
      put(dir, engine, "defmodule Axonn.Engine.Late do\n  def at, do: DateTime.utc_now()\nend\n")

      put(
        dir,
        "apps/a/lib/plain.ex",
        "defmodule A.Plain do\n  def at, do: DateTime.utc_now()\nend\n"
      )

      assert [%{file: ^engine, line: 2, message: message}] = findings(dir, "wall_clock")
      assert message =~ "Engine.Clock.now/0"
    end
  end

  describe "a public host" do
    @describetag scenario: "testing/FR-053/S7"

    @tag :tmp_dir
    test "needs the reference tier; loopback does not", %{tmp_dir: dir} do
      tree(dir)
      public = "apps/a/test/github_test.exs"

      put(dir, public, """
      defmodule A.GithubTest do
        use ExUnit.Case, async: true
        test "fetches", do: Req.get!("https://api.github.com/repos")
      end
      """)

      put(dir, "apps/a/test/loopback_test.exs", """
      defmodule A.LoopbackTest do
        use ExUnit.Case, async: true
        test "fetches", do: Req.get!("http://127.0.0.1:4001/health")
      end
      """)

      put(dir, "apps/a/test/reference_test.exs", """
      defmodule A.ReferenceTest do
        use ExUnit.Case, async: true
        @moduletag :integration_reference
        test "fetches", do: Req.get!("https://api.github.com/repos")
      end
      """)

      put(dir, "apps/a/test/tagged_test.exs", """
      defmodule A.TaggedTest do
        use ExUnit.Case, async: true

        describe "the reference" do
          @describetag :integration_reference
          test "fetches", do: Req.get!("https://api.github.com/repos")
        end

        @tag :integration_reference
        test "fetches too" do
          Req.get!("https://api.github.com/users")
        end
      end
      """)

      assert [%{file: ^public, line: 3, message: message}] = findings(dir, "internet_host")
      assert message =~ "loopback"
      assert message =~ "Req.Test"
    end
  end

  describe "a stale permitted site" do
    @describetag scenario: "testing/FR-053/S8"

    @tag :tmp_dir
    test "is reported, naming the entry and saying to drop it", %{tmp_dir: dir} do
      tree(dir)
      rel = "apps/axonn_web/test/support/browser_merge.ex"
      put(dir, rel, "defmodule AxonnWeb.BrowserMerge do\n  def assigns(view), do: view\nend\n")

      assert %{line: nil, message: message} =
               Enum.find(findings(dir, "hygiene_permitted"), &(&1.file == rel))

      assert message =~ "process_internals"
      assert message =~ "drop it"
    end
  end
end
