defmodule Gatehouse.Tests.SeededRunsOneCompileTest do
  # protects: testing/FR-009, testing/FR-1229, the side-by-side seeds of `package_repeat` run over the one compile before them, so a suite's in-process compile from another directory changes nothing and leaves the build on the code path of the seed and of the `elixir` children it starts
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.SuiteChecks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  defp fixture(dir) do
    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.1.0", deps: []]
    end
    """)

    File.mkdir_p!(Path.join(dir, "lib"))

    File.write!(Path.join(dir, "lib/late.ex"), """
    defmodule Fixture.Late do
      @moduledoc "Loaded by no test before the in-process compile."
      def ok, do: :ok
    end
    """)

    File.mkdir_p!(Path.join(dir, "test"))
    File.write!(Path.join(dir, "test/test_helper.exs"), "ExUnit.start()\n")

    # A Mix task run in-process from another directory, as gatehouse's
    # own `reap_worktrees` test does, then an `elixir` child over the
    # seed's code path, as its heavy-queue tests start.
    File.write!(Path.join(dir, "test/late_test.exs"), """
    defmodule LateTest do
      use ExUnit.Case

      test "an in-process compile from another directory keeps the build loaded" do
        File.cd!(System.tmp_dir!(), fn -> Mix.Task.run("compile") end)
        assert Code.ensure_loaded?(Fixture.Late)

        paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
        assert {"ok\\n", 0} = System.cmd("elixir", paths ++ ["-e", "IO.puts(Fixture.Late.ok())"])
      end
    end
    """)
  end

  @tag subject: "Gatehouse.Tests.SuiteChecks.seeded_runs/3"
  test "two seeds side by side keep the build on the code path after an in-process compile",
       %{tmp_dir: dir} do
    fixture(dir)

    results = SuiteChecks.seeded_runs(dir, 2, side_by_side: true, max_cases: 1)

    assert [{_, []}, {_, []}] = results
  end
end
