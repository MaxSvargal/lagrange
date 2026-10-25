defmodule Axonn.Engine.Flow.StrandedTest do
  @moduledoc "`agents/FR-543`: the flow runs a new version left running with no job, and their ending."
  # Sync: node_global -- reads every stage job in the shared queue.
  use Axonn.Engine.Test.DataCase, async: false

  import Ecto.Query

  alias Axonn.Engine.Flow.Stranded
  alias Axonn.Engine.Test
  alias Axonn.Engine.Test.Flows.Versions

  @moduletag given: [:tenant, scope: :platform_admin]

  defp parked(scope) do
    waiting = Test.run(Versions.V1, %{}, scope: scope)
    Test.until(:enrich)
    parked = Test.signal(waiting, :reviewed, %{})
    Test.until(nil)
    parked.run
  end

  defp drop_jobs(run_id) do
    from(j in Oban.Job, where: fragment("?->>'run_id'", j.args) == ^run_id)
    |> then(&Oban.Repo.delete_all(Oban.config(), &1))
  end

  @tag subject: "Axonn.Engine.Flow.Stranded#list-and-finish"
  test "the listing names only the run with no job, and applying ends only it", %{scope: scope} do
    on_exit(fn -> Test.until(nil) end)
    stranded = parked(scope)
    {_count, nil} = drop_jobs(stranded.id)
    healthy = parked(scope)

    assert Enum.map(Stranded.list(), & &1.id) == [stranded.id]

    assert {:ok, report} = Stranded.report(true)
    assert report =~ "1 flow runs ended"
    assert report =~ "#{stranded.id} flow_versions review"

    ended = Test.Report.read(stranded.id, scope).run
    assert {ended.state, ended.terminal_cause} == {:failed, :flow_changed}
    assert Test.Report.read(healthy.id, scope).run.state == :running
    assert Stranded.list() == []
  end
end
