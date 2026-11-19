defmodule Lagrange.Observability.StateTest do
  @moduledoc "A state record replaces its subject and leaves one event of the change (`observability/FR-020`)."
  use Lagrange.Observability.DataCase, async: true

  alias Lagrange.Observability

  @kind "openspec.change"

  @tag scenario: "observability/FR-020/S1"
  test "a repeated state leaves no event" do
    key = "keep-the-live-cluster-#{System.unique_integer([:positive])}"
    put = &Observability.put_state!(@kind, key, %{"status" => &1}, authorize?: false)

    put.("approved")
    put.("approved")
    put.("approved")
    state = put.("in-progress")

    assert state.value == %{"status" => "in-progress"}

    assert [%{from: %{"status" => "approved"}, to: %{"status" => "in-progress"}}] =
             Observability.state_history!(@kind, key, authorize?: false)
  end

  @tag scenario: "observability/FR-020/S1"
  test "an older record leaves the newer value" do
    key = "dev1-#{System.unique_integer([:positive])}"
    now = DateTime.utc_now()

    put = fn status, at ->
      Lagrange.Observability.State
      |> Ash.Changeset.for_create(
        :put,
        %{subject_kind: @kind, subject_key: key, value: %{"status" => status}, at: at},
        authorize?: false
      )
      |> Ash.create!()
    end

    put.("approved", DateTime.add(now, -60))
    put.("in-progress", now)
    state = put.("approved", DateTime.add(now, -30))

    assert state.value == %{"status" => "in-progress"}
    assert state.changed_at == now

    assert [%{to: %{"status" => "in-progress"}}] =
             Observability.state_history!(@kind, key, authorize?: false)
  end
end
