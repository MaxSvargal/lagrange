defmodule Lagrange.Hosting.StrandedSandboxesTest do
  @moduledoc """
  `sandbox/FR-305`: a sandbox failed by a host cause and one still
  starting past the start's hold are counted, a tenant-cause failure is
  not, and the count fires an operator alert that resolves when nothing
  is stranded.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.ApplicationLiveness
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.StrandedSandboxes
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.CheckApplications

  @stack :stranded

  setup do
    Mechanism.install(:healthy, stack: @stack)
    :ok
  end

  @tag scenario: "sandbox/FR-305/S1"
  test "a host-cause failed sandbox and one starting past the hold are counted" do
    _tenant_failed = failed(:application_failed)
    failed = failed(:mechanism_error)

    _starting = starting()
    now = DateTime.utc_now()

    assert StrandedSandboxes.count(now) == %{failed: 1, stuck: 0}
    assert StrandedSandboxes.count(past_hold(now)) == %{failed: 1, stuck: 1}

    Ash.update!(failed, %{}, action: :mark_destroyed, authorize?: false)
    assert StrandedSandboxes.count(past_hold(now)) == %{failed: 0, stuck: 1}
  end

  @tag scenario: "sandbox/FR-305/S2"
  test "a stranded count fires an operator alert, a new count replaces it, none resolves it" do
    _tenant_failed = failed(:application_failed)
    assert StrandedSandboxes.evaluate() == %{failed: 0, stuck: 0}
    assert firing() == []

    failed = failed(:mechanism_error)

    StrandedSandboxes.evaluate()
    assert [first] = firing()
    assert first.rule =~ "sandboxes.stranded: 1 failed, 0 starting"

    _starting = starting()
    StrandedSandboxes.evaluate(now: past_hold(DateTime.utc_now()))
    assert [second] = firing()
    assert second.rule =~ "1 failed, 1 starting"
    assert Ash.get!(Lagrange.Observability.Alert, first.id, authorize?: false).state == :resolved

    Ash.update!(failed, %{}, action: :mark_destroyed, authorize?: false)
    StrandedSandboxes.evaluate()
    assert firing() == []
  end

  @tag scenario: "sandbox/FR-305/S3"
  test "the minute's application check moves the alert, a one-sandbox check does not" do
    failed = failed(:timeout)

    CheckApplications.perform(%Oban.Job{args: %{"sandbox_id" => failed.id}})
    assert firing() == []

    CheckApplications.perform(%Oban.Job{args: %{}})
    assert [alert] = firing()
    assert alert.rule =~ "1 failed"
  end

  defp firing, do: Lagrange.Observability.firing_alerts!("sandboxes.stranded", authorize?: false)

  defp past_hold(now), do: DateTime.add(now, ApplicationLiveness.hold_ms() + 1_000, :millisecond)

  defp failed(reason),
    do: Ash.update!(provision(), %{reason: reason}, action: :mark_failed, authorize?: false)

  defp starting do
    provision()
    |> Ash.update!(
      %{mechanism_ref: "ref-#{System.unique_integer([:positive])}", address: "127.0.0.1:1"},
      action: :mark_provisioned,
      authorize?: false
    )
    |> Ash.update!(%{}, action: :mark_starting, authorize?: false)
  end

  defp provision do
    SandboxRecord
    |> Ash.Changeset.for_create(
      :provision,
      %{
        id: Ash.UUID.generate(),
        owner_ref: "owner-#{System.unique_integer([:positive])}",
        environment_ref: Ash.UUID.generate(),
        template_ref: "conformance-template",
        mechanism: @stack
      },
      authorize?: false
    )
    |> Ash.create!()
  end
end
