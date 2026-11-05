defmodule Lagrange.Engine.Flow.PinnedSettingsTest do
  @moduledoc "`engine/FR-553`: a run keeps the settings it was admitted with."
  # protects: engine/FR-553/S1 - a run paused before a settings edit takes the
  # branch its pinned settings pick; a run admitted after takes the new one.
  # protects: engine/FR-553/S2 - status answers the pinned values and their
  # version after a later write.
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.SettingsFlows.Approval
  alias Lagrange.Examples.Given

  @moduletag given: [:tenant]

  defp write(values, scope),
    do: Lagrange.Engine.write_flow_settings!(:settings_approval, values, scope: scope)

  defp roles(report), do: Enum.map(report.stages, & &1.role)

  @tag scenario: "engine/FR-553/S1"
  test "an edit mid-run changes only new runs", %{tenant: tenant} do
    {_manager, scope} = Given.actor(:member, tenant)
    write(%{route: :single}, scope)

    paused = Test.run(Approval, %{"topic" => "a laptop"}, scope: scope)
    assert paused.gate
    assert paused.run.settings_version == 1

    write(%{route: :two_level}, scope)

    done = Test.answer(paused, :approve)
    assert done.run.state == :completed
    assert :single in roles(done)
    refute :two_level in roles(done)

    fresh = Test.run(Approval, %{"topic" => "a desk"}, scope: scope)
    assert fresh.run.settings_version == 2

    later = Test.answer(fresh, :approve)
    assert :two_level in roles(later)
    refute :single in roles(later)
  end

  @tag scenario: "engine/FR-553/S1"
  @tag subject: "Lagrange.Engine.Flow.Settings#no-row-runs-code-defaults"
  test "a run of a tenant with no row takes the code defaults", %{tenant: tenant} do
    {_manager, scope} = Given.actor(:member, tenant)

    report = Test.run(Approval, %{"topic" => "a chair"}, scope: scope)
    assert report.run.settings_version == nil
    assert report.run.settings == %{"threshold" => "0", "route" => "single"}
  end

  @tag scenario: "engine/FR-553/S2"
  test "the run shows which settings it ran with", %{tenant: tenant} do
    {_manager, scope} = Given.actor(:member, tenant)

    for route <- [:two_level, :two_level, :single],
        do: write(%{route: route, threshold: 10}, scope)

    report = Test.run(Approval, %{"topic" => "a lamp"}, scope: scope)
    write(%{route: :two_level}, scope)

    assert {:ok, status} = Lagrange.Engine.Flow.status(report.run.id, scope: scope)
    assert status.settings_version == 3
    assert %{route: :single, threshold: threshold} = status.settings
    assert Decimal.equal?(threshold, 10)
  end
end
