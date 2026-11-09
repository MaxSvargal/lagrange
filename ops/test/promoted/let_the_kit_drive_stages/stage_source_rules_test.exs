defmodule Axonn.Promoted.LetTheKitDriveStages.StageSourceRulesTest do
  @moduledoc """
  Promoted out of the archived change let-the-kit-drive-stages.

  `testing/FR-068/S2`: stopping every stage is refused.
  """
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  describe "stopping every stage" do
    @describetag subject: "Ops.Gates.SourceRules.findings/2"

    test "is refused naming the file and line", %{tmp_dir: dir} do
      SourceRules.load()
      rel = "packages/a/test/kill_test.exs"

      put(dir, rel, """
      defmodule A.KillTest do
        use ExUnit.Case, async: true

        test "kills" do
          for pid <- Task.Supervisor.children(Lagrange.Engine.StageSupervisor),
              do: Process.exit(pid, :kill)
        end
      end
      """)

      assert [%{file: ^rel, line: 5, message: message}] =
               SourceRules.findings(dir, "stage_kills_scoped")

      assert message =~ "stop_started_by"
    end
  end
end
