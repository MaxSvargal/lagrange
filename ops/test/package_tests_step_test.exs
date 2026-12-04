defmodule Ops.PackageTestsStepTest do
  @moduledoc "The `package_tests` step runs every check of `Ops.PackageTests.checks/0` (`verification/FR-1048`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, name, body) do
    path = Path.join(dir, name)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @tag scenario: "verification/FR-1048/S1"
  test "a builder word in a package test is a finding of the step", %{tmp_dir: dir} do
    put(dir, "test/b_test.exs", "defmodule BTest do\n  test \"a lane finishes\" do\n  end\nend\n")

    assert [%{file: "test/b_test.exs", detail: detail}] =
             for(
               {:vocabulary, _verdict, finding} <- Ops.PackageTests.report(dir, false),
               do: finding
             )

    assert detail =~ "lane"
  end

  @tag scenario: "verification/FR-1048/S2"
  test "a package that breaks each check once is named by every check", %{tmp_dir: dir} do
    put(dir, "test/a_test.exs", "defmodule ATest do\n  use Axonn.DataCase\nend\n")
    put(dir, "test/b_test.exs", "defmodule BTest do\n  test \"a lane finishes\" do\n  end\nend\n")

    put(dir, "test/c_test.exs", """
    defmodule CTest do
      use ExUnit.Case
      @tag subject: "Kernel.thing"
      test "one", do: :ok
      @tag subject: "Kernel.thing"
      test "two", do: :ok
    end
    """)

    put(dir, "test/f_test.exs", "defmodule FTest do\n  use ExUnit.Case, async: false\nend\n")
    put(dir, "test/s_test.exs", "defmodule STest do\n  test \"s\", do: Process.sleep(1)\nend\n")
    put(dir, "test/fixtures/site.json", ~s({"root": "/Users/someone/project"}\n))
    put(dir, "test.ceiling", "lines 10\nretired 3\n")

    named = dir |> Ops.PackageTests.report(false) |> Enum.map(&elem(&1, 0)) |> MapSet.new()

    assert MapSet.subset?(MapSet.new(Ops.PackageTests.checks()), named),
           "unnamed: #{inspect(Ops.PackageTests.checks() -- MapSet.to_list(named))}"
  end
end
