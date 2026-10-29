defmodule Lagrange.Engine.Flow.VersionResumeTest do
  @moduledoc "`agents/FR-543`: a run goes on under its flow's next version, or ends visibly."
  # Sync: node_global -- swaps the registry the stages queue reads and binds a global telemetry handler.
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine.Flow.Conformance
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.Flows.Versions

  @moduletag given: [:tenant, scope: :platform_admin]
  @parked [at: :enrich, signals: [reviewed: %{}]]

  setup do
    test = self()
    id = {__MODULE__, make_ref()}

    :telemetry.attach(
      id,
      [:lagrange, :test, :flow_body],
      fn _event, _measure, meta, _ -> send(test, {:hit, meta.step}) end,
      nil
    )

    on_exit(fn ->
      :telemetry.detach(id)
      Test.until(nil)
    end)

    :ok
  end

  defp hits do
    receive do
      {:hit, step} -> [step | hits()]
    after
      0 -> []
    end
  end

  @tag subject: "Lagrange.Engine.Flow.Conformance.assert_renamed/resumes-without-rerun"
  test "a renamed step resumes, and the step before it is not run again", %{scope: scope} do
    done =
      Conformance.assert_renamed(Versions.V1, Versions.Renamed,
        scope: scope,
        signal: {:reviewed, %{}}
      )

    assert hits() == [:outline, :enrich, :publish]

    assert Enum.frequencies_by(done.stages, & &1.role) ==
             %{outline: 1, review: 1, enrich: 1, publish: 1}
  end

  @tag subject: "Lagrange.Engine.Flow.Conformance.assert_retired/resumes-at-retire-target"
  test "a job naming a retired step resumes at the step its retire names", %{scope: scope} do
    Conformance.assert_retired(Versions.V1, Versions.Retired, @parked ++ [scope: scope])

    assert hits() == [:outline, :publish]
  end

  @tag subject: "Lagrange.Engine.Flow.Conformance.assert_dropped/fails-flow-changed"
  test "a job naming a step no declaration resolves fails its run with :flow_changed",
       %{scope: scope} do
    Conformance.assert_dropped(Versions.V1, Versions.Dropped, @parked ++ [scope: scope])

    assert hits() == [:outline]
  end
end
