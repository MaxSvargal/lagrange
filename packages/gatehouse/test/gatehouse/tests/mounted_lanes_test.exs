defmodule Gatehouse.Tests.MountedLanesTest do
  @moduledoc """
  `Gatehouse.Tests.Lanes.mounted/2`: a lane that names test files runs with the kit's mount off,
  so each directory with a mount gets one lane of its own that runs its mounted derived suites
  with the mount on.
  """
  use ExUnit.Case, async: true
  # guards: under the CI lane env the mounted derived suites of a touched package run nowhere

  alias Gatehouse.Tests.Lanes

  defmodule Table do
    @moduledoc false
    def mounted("packages/a"), do: ["--exclude", "test", "--include", "derived"]
    def mounted(_dir), do: nil
  end

  @tag subject: "Gatehouse.Tests.Lanes/a-package-with-a-mount-gets-a-mount-on-lane"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "the planned lanes of a package with a mount include one mount-on lane", %{tmp_dir: tmp} do
    run = Path.join(tmp, "run.etf")
    File.write!(run, :erlang.term_to_binary(%{root: tmp}))

    lanes = [
      {"a-1", "packages/a", ["--max-cases", "4", "test/a/b_test.exs"], [{"K", "v"}]},
      {"a-2", "packages/a", ["--max-cases", "4", "test/a/c_test.exs"], [{"K", "v"}]},
      {"b", "packages/b", ["test/b/d_test.exs"], []},
      {"whole", "packages/c", ["--exclude", "slow"], []}
    ]

    recorded = Lanes.recorded(lanes, %{run: run})
    planned = Lanes.plan(recorded, [], Table)

    assert [{"a-mounted", "packages/a", args, env}] =
             Enum.filter(planned, &(elem(&1, 0) =~ "mounted"))

    assert length(planned) == length(lanes) + 1
    assert args == ["--max-cases", "4", "--exclude", "test", "--include", "derived"]
    assert {"K", "v"} in env
    refute List.keymember?(env, "LAGRANGE_TEST_KIT_MOUNT", 0)
    # Its run excludes every file's other tests: recorded, each would read as a skip.
    refute List.keymember?(env, "GATEHOUSE_TEST_PASSES", 0)

    for {_name, "packages/a", _args, env} <- recorded do
      assert {"LAGRANGE_TEST_KIT_MOUNT", "0"} in env
    end
  end

  @tag subject: "Gatehouse.Tests.Lanes/a-table-with-no-mount-adds-no-lane"
  test "a table that names no mount, or lanes that mount already, add no lane" do
    named = [{"a", "packages/a", ["test/a/b_test.exs"], []}]
    whole = [{"a", "packages/a", [], []}]

    assert [] = Lanes.mounted(Lanes.recorded(named, %{run: "/tmp/run.etf"}), Lanes.OneSuite)
    assert [] = Lanes.mounted(Lanes.recorded(whole, %{run: "/tmp/run.etf"}), Table)
  end
end
