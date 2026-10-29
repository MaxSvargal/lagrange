defmodule Lagrange.Operators.PermissionsTest do
  @moduledoc "Who may grant and revoke an operator permission (`operators/FR-012`)."
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  alias Lagrange.Operators
  alias Lagrange.Operators.AuditEvent
  alias Lagrange.Operators.Permissions

  @permission Permissions.fetch(:configures_agents?)

  defp operator(grant?) do
    {:ok, operator} =
      Operators.create_operator("perm-#{System.unique_integer([:positive])}@example.com",
        authorize?: false
      )

    if grant?,
      do: Operators.grant_agent_configuration!(operator, authorize?: false),
      else: operator
  end

  defp fresh(operator),
    do: Ash.Resource.put_metadata(operator, :stepped_up_at, DateTime.utc_now())

  defp stale(operator),
    do:
      Ash.Resource.put_metadata(
        operator,
        :stepped_up_at,
        DateTime.add(DateTime.utc_now(), -11, :minute)
      )

  @tag subject: "Lagrange.Operators.Permissions/holder-fresh-second-factor-grants"
  test "a holder with a fresh second factor grants, audited as the actor" do
    holder = operator(true)
    target = operator(false)

    assert {:ok, granted} = Permissions.set(target, @permission, :grant, "on call", fresh(holder))
    assert granted.configures_agents?

    [entry] =
      AuditEvent
      |> Ash.Query.filter(target_id == ^to_string(target.id) and operator_id == ^holder.id)
      |> Ash.read!(authorize?: false)

    assert entry.action == "grant_agent_configuration"
    assert entry.reason == "on call"
    assert entry.metadata["permission"] == "configures_agents?"

    assert {:ok, revoked} =
             Permissions.set(granted, @permission, :revoke, "rotated", fresh(holder))

    refute revoked.configures_agents?
  end

  @tag subject: "Lagrange.Operators.Permissions/operator-without-permission-refused"
  test "an operator without the permission is refused" do
    target = operator(false)

    assert {:error, %Ash.Error.Forbidden{}} =
             Permissions.set(target, @permission, :grant, "why", fresh(operator(false)))
  end

  @tag subject: "Lagrange.Operators.Permissions/holder-without-fresh-second-factor"
  test "a holder without a fresh second factor is refused" do
    target = operator(false)

    assert {:error, %Ash.Error.Forbidden{}} =
             Permissions.set(target, @permission, :grant, "why", stale(operator(true)))

    assert {:error, %Ash.Error.Forbidden{}} =
             Permissions.set(target, @permission, :grant, "why", operator(true))
  end

  @tag subject: "Lagrange.Operators.Permissions/flag-grant-action-sets-listed"
  test "every flag a grant action sets is listed" do
    granted =
      for action <- Ash.Resource.Info.actions(Lagrange.Operators.Operator),
          action.type == :update,
          String.starts_with?(to_string(action.name), "grant_"),
          do: action.name

    assert Enum.sort(granted) == Enum.sort(Enum.map(Permissions.all(), & &1.grant))
  end
end
