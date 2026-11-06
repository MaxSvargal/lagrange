defmodule Gatehouse.Tests.SuiteChecksTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Fixture
  alias Gatehouse.Tests.Quarantine
  alias Gatehouse.Tests.Speed
  alias Gatehouse.Tests.SuiteChecks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, path, body) do
    file = Path.join(dir, path)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, body)
  end

  defp sync_module(name, reason) do
    """
    defmodule A.#{Macro.camelize(name)}Test do
    #{reason}  use ExUnit.Case, async: false

      @tag subject: "A.#{name}"
      test "it holds", do: :ok
    end
    """
  end

  describe "the sync reason" do
    test "async: false with no `# Sync:` line above is refused at its line", %{tmp_dir: dir} do
      put(dir, "test/bare_test.exs", sync_module("bare", ""))
      put(dir, "test/held_test.exs", sync_module("held", "  # Sync: node_cwd\n"))

      assert [%{file: "test/bare_test.exs", line: 2, detail: detail}] =
               SuiteChecks.findings(dir, :sync)

      assert detail =~ "no `# Sync:` reason"
    end

    test "a reason must begin with an intrinsic reason or a resource test/shares.exs declares",
         %{tmp_dir: dir} do
      put(dir, "test/shares.exs", "[app_env: :serial]\n")
      put(dir, "test/free_test.exs", sync_module("free", "  # Sync: fails when run async\n"))
      put(dir, "test/named_test.exs", sync_module("named", "  # Sync: app_env, node_cwd -- x\n"))

      assert [%{file: "test/free_test.exs", line: 3, detail: detail}] =
               SuiteChecks.findings(dir, :sync)

      assert detail =~ "compiles_modules, node_cwd, production_host, app_env"
    end

    test "a module written out by a heredoc is not held to the reason", %{tmp_dir: dir} do
      written = sync_module("free", "  # Sync: fails when run async\n")

      put(
        dir,
        "test/writer_test.exs",
        "defmodule A.WriterTest do\n  @source \"\"\"\n#{written}\"\"\"\nend\n"
      )

      assert File.read!(Path.join(dir, "test/writer_test.exs")) =~ "async: false"
      assert SuiteChecks.findings(dir, :sync) == []
    end

    test "the sync row counts each test file that uses a case with async: false",
         %{tmp_dir: dir} do
      put(dir, "test/bare_test.exs", sync_module("bare", ""))
      put(dir, "test/held_test.exs", sync_module("held", "  # Sync: node_cwd\n"))
      put(dir, "test.ceiling", "lines 999\nsync 1\n")

      assert SuiteChecks.sync_count(dir) == 2

      assert [%{report: true, detail: detail}] =
               SuiteChecks.over(dir, SuiteChecks.counts(dir))

      assert detail =~ "sync 2 > 1"
    end
  end

  describe "the overlap and private scans" do
    test "a key two tests hold is reported with both", %{tmp_dir: dir} do
      put(dir, "test/a_test.exs", """
      defmodule A.ATest do
        use ExUnit.Case
        @tag subject: "same"
        test "one", do: :ok
        @tag subject: "same"
        test "two", do: :ok
      end
      """)

      assert [%{detail: detail}] = SuiteChecks.findings(dir, :overlap)
      assert detail =~ "same is held by"
      assert detail =~ ~s|a_test.exs:4 "one"|
    end

    @tag scenario: "verification/FR-1001/S1"
    test "a tree with no test is reported as read 0 tests, not passed", %{tmp_dir: dir} do
      File.mkdir_p!(Path.join(dir, "test"))

      assert [%{report: true, detail: detail}] = SuiteChecks.findings(dir, :overlap)
      assert detail =~ "read 0 tests under test/"

      put(dir, "test/a_test.exs", """
      defmodule A.ATest do
        use ExUnit.Case
        @tag subject: "one"
        test "one", do: :ok
      end
      """)

      assert SuiteChecks.findings(dir, :overlap) == []
    end

    test "a local path, a private address and a credential are each named", %{tmp_dir: dir} do
      put(dir, "test/leak_test.exs", """
      # /Users/someone/project
      # mail someone@corp.io or https://intranet.corp.io
      # https://example.com and user@example.org are fine
      # ghp_abcdefghijklmnopqrstuvwxyz
      """)

      details = dir |> SuiteChecks.findings(:private) |> Enum.map(& &1.detail)

      assert details == [
               "a local path: /Users/someone",
               "a personal e-mail address: someone@corp.io",
               "a credential"
             ]
    end
  end

  describe "the suites" do
    test "are the directories at the configured depth holding a ceiling file", %{tmp_dir: dir} do
      put(dir, ".gatehouse.exs", "[tests: [app_depth: 2]]\n")
      put(dir, "apps/a/test.ceiling", "lines 1\n")
      put(dir, "libs/b/test.ceiling", "lines 1\n")
      put(dir, "c/test.ceiling", "lines 1\n")

      assert Quarantine.suites(dir) == ["apps/a", "libs/b"]
    end
  end

  describe "the speed check" do
    defp row(file, ms, slow \\ nil), do: %{file: file, ms: ms, slow: slow}

    test "a file over two seconds without a slow reason is reported with its time" do
      rows = [
        row("test/quick_test.exs", 40),
        row("test/heavy_test.exs", 3_000),
        row("test/reasoned_test.exs", 5_000, "compiles a generated app")
      ]

      assert [%{file: "test/heavy_test.exs", report: true, detail: detail}] =
               Speed.speed(rows, budget_s: 1_000, wall_s: 10)

      assert detail =~ "3.0 s"
    end

    test "a run over budget by more than a fifth names its five slowest files" do
      rows = for n <- 1..8, do: row("test/f#{n}_test.exs", n * 100)

      assert [%{file: nil, detail: detail}] = Speed.speed(rows, budget_s: 100, wall_s: 130)

      for n <- 4..8, do: assert(detail =~ "test/f#{n}_test.exs")
      refute detail =~ "test/f3_test.exs"
      assert [] = Speed.speed(rows, budget_s: 100, wall_s: 119)
    end

    test "the report keeps the suite's own files; the baseline names known slow ones",
         %{tmp_dir: dir} do
      path = Path.join(dir, "timing.json")

      File.write!(
        path,
        JSON.encode!(%{
          "wall_ms" => 4_000,
          "files" => [
            %{"file" => "test/slow_test.exs", "ms" => 3_000, "slow" => nil},
            %{"file" => "/elsewhere/grader_test.exs", "ms" => 9_000, "slow" => nil}
          ]
        })
      )

      assert {[%{file: "test/slow_test.exs", ms: 3_000}], 4.0} = Speed.report(path)

      put(dir, "test.ceiling", "wall 100\n")
      assert {:ok, 100} = Speed.budget(dir)
      put(dir, "slow.baseline", "# known\ntest/slow_test.exs\n")
      assert Speed.after_suite(dir, path, false) == []
    end
  end

  describe "the repeat check" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @describetag timeout: 300_000

    test "names the order-dependent test and a seed that fails it" do
      dir = Fixture.write!("seeded_package", "seeded")
      on_exit(fn -> File.rm_rf!(dir) end)

      assert [%{test: test, seed: seed}] = SuiteChecks.repeat(dir, 8)
      assert test =~ "reads what the other wrote"

      {_out, status} =
        System.cmd("mix", ["test", "--seed", to_string(seed)],
          cd: dir,
          env: [{"MIX_ENV", "test"}]
        )

      assert status != 0
    end
  end

  @tag subject: "Gatehouse.Tests.SuiteChecks.failures/1"
  test "a failed property and a failed doctest are read as failures, as a failed test is" do
    out = """
    Running ExUnit with seed: 858343, max_cases: 28

      1) property every id is indexed (A.IndexTest)
         test/a/index_test.exs:102
         ** (ExUnitProperties.Error) failed with generated values (after 3 successful runs):
         got: ** (File.Error) could not make directory "tmp/run9": no space left on device

      2) doctest A.Index.rows/1 (1) (A.IndexTest)
         test/a/index_test.exs:4
         Doctest failed

      3) test a row per id (A.IndexTest)
         test/a/index_test.exs:20
         Assertion with == failed

    Finished in 0.1 seconds (0.1s async, 0.00s sync)
    1 property, 1 doctest, 1 test, 3 failures
    """

    assert [property, doctest, test] = SuiteChecks.failures(out)

    assert %{test: "property every id is indexed (A.IndexTest)", file: "test/a/index_test.exs"} =
             property

    assert property.detail =~ "no space left on device"
    assert doctest.test == "doctest A.Index.rows/1 (1) (A.IndexTest)"
    assert test.test == "test a row per id (A.IndexTest)"
  end

  @tag subject: "testing/FR-303/S3/a-ceiling-for-a-missing-path-fails"
  test "a test.ceiling row no check reads is stale", %{tmp_dir: dir} do
    put(dir, "test.ceiling", "lines 10\nhygiene_sleep 0\nretired 3\n")

    assert [%{file: "test.ceiling", detail: "retired: a row no check reads; drop it"}] =
             SuiteChecks.findings(dir, :stale)
  end
end
