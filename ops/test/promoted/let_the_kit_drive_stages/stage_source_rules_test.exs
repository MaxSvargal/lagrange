defmodule Axonn.Promoted.LetTheKitDriveStages.StageSourceRulesTest do
  @moduledoc """
  Promoted out of the archived change let-the-kit-drive-stages.

  `testing/FR-067`: a new hand drain of the stage queue is reported.
  `testing/FR-068/S2`: stopping every stage is refused.
  """
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag :tmp_dir

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  describe "a new hand drain" do
    @describetag subject: "Ops.Gates.SourceRules.findings/2"

    test "is reported naming the file and line", %{tmp_dir: dir} do
      SourceRules.load()
      rel = "apps/a/test/drain_test.exs"

      put(dir, "packages/lagrange_engine/lib/stage_worker.ex", """
      defmodule Lagrange.Engine.StageWorker do
        use Oban.Worker, queue: :stages
      end
      """)

      put(dir, rel, """
      defmodule A.DrainTest do
        use ExUnit.Case, async: true
        test "drains", do: Oban.drain_queue(queue: :mail)
        test "settles", do: Oban.drain_queue(queue: :stages, with_recursion: true)
      end
      """)

      assert [%{file: ^rel, line: 4, message: message}] =
               SourceRules.findings(dir, "platform_mechanics")

      assert message =~ "settle/2"
    end
  end

  describe "stopping every stage" do
    @describetag subject: "Ops.Gates.SourceRules.findings/2"

    test "is refused naming the file and line", %{tmp_dir: dir} do
      SourceRules.load()
      rel = "apps/a/test/kill_test.exs"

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
