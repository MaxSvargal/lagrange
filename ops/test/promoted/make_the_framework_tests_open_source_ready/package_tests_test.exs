defmodule Axonn.Promoted.MakeTheFrameworkTestsOpenSourceReady.PackageTestsTest do
  @moduledoc """
  Promoted out of the archived change make-the-framework-tests-open-source-ready.

  `testing/FR-006/S1`, `FR-007`, `FR-008`, `FR-009/S1-S2`, `FR-010` -- what a
  framework package's test tree may hold, read by `Ops.PackageTests` and `Gatehouse.Tests.SuiteChecks`.
  """
  use ExUnit.Case, async: true

  @moduletag closure: :tree
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @moduletag slow: "scans every package tree in the repository"

  @root Path.expand("../../../..", __DIR__)

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "test"))
    %{dir: dir}
  end

  defp put(dir, name, body), do: File.write!(Path.join([dir, "test", name]), body)

  defp packages do
    packages = Ops.PackageTests.packages(@root)
    assert "packages/lagrange_resource" in packages
    packages
  end

  defp checks(check),
    do:
      if(check in Gatehouse.Tests.SuiteChecks.checks(),
        do: Gatehouse.Tests.SuiteChecks,
        else: Ops.PackageTests
      )

  defp clean!(check) do
    case Keyword.fetch(Ops.PackageTests.verdicts(), check) do
      {:ok, :blocking} -> none!(check)
      {:ok, :reported} -> :ok
      :error -> flunk("#{check} is asserted here and missing from Ops.PackageTests.verdicts/0")
    end
  end

  defp none!(check) do
    Gatehouse.SourceCache.memoized(fn _memo ->
      for package <- packages() do
        assert checks(check).findings(Path.join(@root, package), check) == [],
               "#{package} #{check}"
      end
    end)
  end

  @tag subject: "testing/FR-006/a-package-test-that-names-the-app-or-its"
  test "a package test that names the app or its support is reported", %{dir: dir} do
    put(dir, "a_test.exs", "defmodule ATest do\n  use Axonn.DataCase\nend\n")
    assert [%{file: "test/a_test.exs", line: 2}] = Ops.PackageTests.findings(dir, :app_refs)
    clean!(:app_refs)

    for package <- packages() do
      deps = File.read!(Path.join([@root, package, "mix.exs"]))
      refute deps =~ ~r/\{:axonn(_web|_admin)?,\s*in_umbrella/, package
    end
  end

  @tag subject: "testing/FR-007/a-builder-word-in-a-package-test-is-reported"
  test "a builder word in a package test is reported with its file", %{dir: dir} do
    put(dir, "b_test.exs", "defmodule BTest do\n  test \"a lane finishes\" do\n  end\nend\n")

    assert [%{file: "test/b_test.exs", detail: detail}] =
             Ops.PackageTests.findings(dir, :vocabulary)

    assert detail =~ "lane"
  end

  @tag subject: "testing/FR-007/today-s-package-tests-hold-no-builder-word"
  test "today's package tests hold no builder word" do
    clean!(:vocabulary)
  end

  @tag subject: "testing/FR-008/two-tests-with-one-subject-key-are-reported"
  test "two tests with one subject key are reported naming both", %{dir: dir} do
    put(dir, "c_test.exs", """
    defmodule CTest do
      use ExUnit.Case
      @tag subject: "Kernel.thing"
      test "one", do: :ok
      @tag subject: "Kernel.thing"
      test "two", do: :ok
    end
    """)

    assert [%{detail: detail}] = Gatehouse.Tests.SuiteChecks.findings(dir, :overlap)
    assert detail =~ "Kernel.thing" and detail =~ "one" and detail =~ "two"
    clean!(:overlap)
  end

  @tag subject: "testing/FR-008/a-package-over-its-line-ceiling-is-reported"
  test "a package over its line ceiling is reported, and every package holds one", %{dir: dir} do
    put(dir, "d_test.exs", String.duplicate("# x\n", 20))
    File.write!(Path.join(dir, "test.ceiling"), "lines 10\nsync 0\n")
    assert {:over, 20, 10} = Gatehouse.Tests.SuiteChecks.ceiling(dir)

    for package <- packages() do
      assert {status, count, ceiling} =
               Gatehouse.Tests.SuiteChecks.ceiling(Path.join(@root, package))

      assert status in [:ok, :over] and is_integer(count) and is_integer(ceiling), package
    end
  end

  @tag subject: "testing/FR-009/a-sleeping-package-test-is-reported-at-its"
  test "a sleeping package test is reported at its line", %{dir: dir} do
    put(
      dir,
      "e_test.exs",
      "defmodule ETest do\n  test \"x\" do\n    Process.sleep(10)\n  end\nend\n"
    )

    assert [%{file: "test/e_test.exs", line: 3}] = Ops.PackageTests.findings(dir, :sleep)
    clean!(:sleep)
  end

  @tag subject: "testing/FR-009/async-false-without-a-sync-reason-is-reported"
  test "async: false without a Sync reason is reported", %{dir: dir} do
    put(dir, "f_test.exs", "defmodule FTest do\n  use ExUnit.Case, async: false\nend\n")

    put(
      dir,
      "g_test.exs",
      "defmodule GTest do\n  # Sync: compiles_modules -- defines G at runtime\n  use ExUnit.Case, async: false\nend\n"
    )

    assert [%{file: "test/f_test.exs"}] = Gatehouse.Tests.SuiteChecks.findings(dir, :sync)
    clean!(:sync)
  end

  @tag subject: "testing/FR-010/a-local-path-in-a-fixture-is-reported-at-its"
  test "a local path in a fixture is reported at its line", %{dir: dir} do
    File.mkdir_p!(Path.join([dir, "test", "fixtures"]))
    put(dir, "fixtures/site.json", ~s({"root": "/Users/someone/project"}\n))

    assert [%{file: "test/fixtures/site.json", line: 1}] =
             Gatehouse.Tests.SuiteChecks.findings(dir, :private)
  end

  @tag subject: "testing/FR-1021/S3"
  test "a check the suite asserts and the verdict table lacks fails naming the check" do
    error = assert_raise ExUnit.AssertionError, fn -> clean!(:unlisted_check) end
    assert error.message =~ "unlisted_check"
  end

  @tag subject: "testing/FR-010/today-s-package-trees-hold-nothing-private"
  test "today's package trees hold nothing private" do
    clean!(:private)
  end
end
