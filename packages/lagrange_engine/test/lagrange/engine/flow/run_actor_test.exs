defmodule Lagrange.Engine.Flow.RunActorTest do
  @moduledoc """
  `engine/FR-554`: each step of a run rebuilds its scope with the person the
  run was admitted for, reloaded from the run's reference, and a person who
  no longer loads fails the run before the step's executor runs.
  """
  # Sync: node_global -- drains the shared stages queue and binds a global telemetry handler.
  use Lagrange.Engine.Test.DataCase, async: false

  # protects: engine/FR-554 -- a step acts as the person who started the run, or not at all

  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.ActorFlows.Notes
  alias Lagrange.Platform.TestSupport.Generators

  @moduletag given: [:tenant]
  setup %{tenant: tenant} do
    test = self()
    id = {__MODULE__, make_ref()}

    :telemetry.attach(
      id,
      [:lagrange, :test, :flow_body],
      fn _event, _measure, meta, _ -> send(test, {:hit, meta.step, meta.data}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)

    {user, _password} = Generators.Accounts.user()
    membership = Generators.Accounts.membership(user, tenant)
    {:ok, person} = Lagrange.Scope.for_tenant(tenant, actor: user)
    %{user: user, membership: membership, person: person}
  end

  defp hits do
    receive do
      {:hit, step, data} -> [{step, data} | hits()]
    after
      0 -> []
    end
  end

  defp field(payload, key), do: Map.get(payload, key, Map.get(payload, String.to_atom(key)))

  @tag scenario: "engine/FR-554/S1"
  test "a step acts as the person who started the run", %{person: person, user: user} do
    report = Test.run(Notes, %{}, scope: person)

    assert report.run.state == :completed
    assert hits() == [{:note_start, user.id}, {:note_later, user.id}]
  end

  @tag scenario: "engine/FR-554/S2"
  test "a removed person stops the run, not a stranger", %{
    person: person,
    user: user,
    membership: membership
  } do
    started = Test.run(Notes, %{}, scope: person, until: :note_later)
    assert hits() == [{:note_start, user.id}]

    :ok = Lagrange.Accounts.withdraw_membership!(membership, authorize?: false)
    report = Test.resume(started)

    assert report.run.state == :failed
    assert report.run.terminal_cause == :execution_failed
    assert [terminal] = for(%{kind: :terminal, payload: payload} <- report.events, do: payload)
    assert field(field(terminal, "detail"), "reason") == "actor_unavailable"
    assert hits() == []
  end
end
