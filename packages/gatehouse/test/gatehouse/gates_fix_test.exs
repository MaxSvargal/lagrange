defmodule Gatehouse.GatesFixTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp fix(dir, commands) do
    steps =
      for {command, at} <- Enum.with_index(commands) do
        "%Gatehouse.Step{name: \"step#{at}\", run: fn _ -> Mix.raise(\"broken\") end, " <>
          "fix: {:run, #{inspect(command)}}}"
      end

    script = """
    Application.ensure_all_started(:mix)
    Application.put_env(:gatehouse, :root, #{inspect(dir)})

    defmodule Broken do
      def steps(:precommit), do: [#{Enum.join(steps, ", ")}]
    end

    Gatehouse.Gates.fix([], gates: Broken)
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
    System.cmd("elixir", paths ++ ["-e", script], cd: dir, stderr_to_stdout: true)
  end

  @tag subject: "verification/FR-911/S1"
  test "verification/FR-911/S1 the run exits non-zero naming the fix that failed", %{tmp_dir: dir} do
    {output, status} = fix(dir, ["exit 3", "touch fixed"])

    assert status != 0
    assert output =~ "fix: these failed:\n  exit 3"
    assert File.exists?(Path.join(dir, "fixed"))
  end

  @tag subject: "verification/FR-911/S2"
  test "verification/FR-911/S2 the run exits 0 when every fix succeeds", %{tmp_dir: dir} do
    assert {_output, 0} = fix(dir, ["touch fixed"])
    assert File.exists?(Path.join(dir, "fixed"))
  end
end
