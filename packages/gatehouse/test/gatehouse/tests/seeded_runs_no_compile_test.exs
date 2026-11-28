defmodule Gatehouse.Tests.SeededRunsNoCompileTest do
  @moduledoc "`testing/FR-009`: seeds run over a compile the caller already did start with `--no-compile`."
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.SuiteChecks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp args_of(dir, opts) do
    log = Path.join(dir, "args.log")
    mix = Path.join(dir, "mix")
    File.write!(mix, "#!/bin/sh\necho \"$@\" >> #{log}\n")
    File.chmod!(mix, 0o755)

    SuiteChecks.seeded_runs(
      dir,
      3,
      [side_by_side: true, max_cases: 1, mix: mix] ++ opts
    )

    log |> File.read!() |> String.split("\n", trim: true)
  end

  @tag subject: "Gatehouse.Tests.SuiteChecks.seeded_runs/3/no-compile-after-the-callers-compile"
  test "each seed of a caller-compiled run gets --no-compile, and a self-compiled run does not",
       %{tmp_dir: dir} do
    skipped = args_of(dir, compile: false)
    assert length(skipped) == 3
    assert Enum.all?(skipped, &(&1 =~ "--no-compile"))

    File.rm!(Path.join(dir, "args.log"))
    compiled = args_of(dir, [])
    assert Enum.count(compiled, &(&1 =~ "--no-compile")) == 0
    assert Enum.count(compiled, &(&1 =~ "test")) == 3
  end
end
