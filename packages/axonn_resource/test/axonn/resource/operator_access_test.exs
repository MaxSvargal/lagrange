defmodule Axonn.Resource.OperatorAccessTest do
  @moduledoc """
  `Axonn.Resource.OperatorAccess` puts its bypasses before the adopting
  resource's own policies, and a step-up policy for `sensitive_actions`
  between them (`platform/FR-004`, `operators/FR-008`). The operator and
  step-up checks are the suite's fakes.
  """
  use ExUnit.Case, async: true

  alias Axonn.Resource.Test.Fakes.Operator
  alias Axonn.Resource.Checks.{ActorIsOperator, RecentSecondFactor}

  defmodule Actor do
    @moduledoc false
    defstruct platform_admin?: false
  end

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Filtered do
    @moduledoc false
    use Ash.Resource,
      domain: Axonn.Resource.OperatorAccessTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      authorizers: [Ash.Policy.Authorizer],
      extensions: [Axonn.Resource.OperatorAccess]

    ets do
      private?(true)
    end

    operator_access do
      sensitive_actions([:suspend])
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, public?: true, allow_nil?: false)
      attribute(:state, :string, public?: true, default: "active")
    end

    actions do
      defaults([:read, create: :*])

      update :suspend do
        change(set_attribute(:state, "suspended"))
      end

      update :rename do
        change(set_attribute(:state, "renamed"))
      end
    end

    policies do
      policy action_type(:read) do
        authorize_if(expr(tenant_id == ^context(:tenant_id)))
      end

      policy action_type(:update) do
        forbid_if(always())
      end
    end
  end

  defmodule Inline do
    @moduledoc false
    use Ash.Resource,
      domain: Axonn.Resource.OperatorAccessTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      authorizers: [Ash.Policy.Authorizer]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, public?: true, allow_nil?: false)
    end

    actions do
      defaults([:read, create: :*])
    end

    policies do
      bypass actor_attribute_equals(:platform_admin?, true) do
        authorize_if(always())
      end

      policy [action([:suspend]), Axonn.Resource.Checks.ActorIsOperator] do
        forbid_unless(Axonn.Resource.Checks.RecentSecondFactor)
        authorize_if(always())
      end

      bypass Axonn.Resource.Checks.ActorIsOperator do
        authorize_if(always())
      end

      policy action_type(:read) do
        authorize_if(expr(tenant_id == ^context(:tenant_id)))
      end

      policy action_type(:update) do
        forbid_if(always())
      end
    end
  end

  setup do
    tenant_id = Ash.UUID.generate()

    [row, _] =
      for resource <- [Filtered, Inline] do
        resource
        |> Ash.Changeset.for_create(:create, %{tenant_id: tenant_id})
        |> Ash.create!(authorize?: false)
      end

    %{tenant_id: tenant_id, row: row, admin: %Actor{platform_admin?: true}, plain: %Actor{}}
  end

  defp run(row, action, actor),
    do: row |> Ash.Changeset.for_update(action, %{}, actor: actor) |> Ash.update()

  defp shape(resource) do
    for policy <- Ash.Policy.Info.policies(resource) do
      {policy.bypass?, policy.condition, Enum.map(policy.policies, &{&1.type, &1.check})}
    end
  end

  @tag subject: "platform/FR-004/bypass-first"
  test "the bypass comes first: an admin reads past a refusing policy, a non-admin is scoped",
       ctx do
    assert [%{bypass?: true} | _] = Ash.Policy.Info.policies(Filtered)
    assert [_row] = Ash.read!(Filtered, actor: ctx.admin)
    assert [] == Ash.read!(Filtered, actor: ctx.plain)
    assert [_row] = Ash.read!(Filtered, actor: ctx.plain, context: %{tenant_id: ctx.tenant_id})
  end

  @tag subject: "platform/FR-004/same-as-hand-written"
  test "the extension and the hand-written policies are the same authorization", ctx do
    assert shape(Filtered) == shape(Inline)

    for actor <- [ctx.admin, ctx.plain, %Operator{}] do
      assert length(Ash.read!(Filtered, actor: actor)) == length(Ash.read!(Inline, actor: actor))
    end
  end

  @tag subject: "operators/FR-008/placement"
  test "the step-up policy sits between the two bypasses" do
    assert [
             %{bypass?: true, condition: [{Ash.Policy.Check.ActorAttributeEquals, _}]},
             %{
               bypass?: nil,
               condition: [
                 {Ash.Policy.Check.Action, [{:action, [:suspend]} | _]},
                 {ActorIsOperator, _}
               ],
               policies: [%{type: :forbid_unless, check_module: RecentSecondFactor} | _]
             },
             %{bypass?: true, condition: [{ActorIsOperator, _}]}
             | _
           ] = Ash.Policy.Info.policies(Filtered)
  end

  @tag subject: "operators/FR-008/step-up"
  test "an operator runs a sensitive action only stepped up; nothing else asks for it", ctx do
    assert {:error, %Ash.Error.Forbidden{}} = run(ctx.row, :suspend, %Operator{})
    assert {:ok, %{state: "suspended"}} = run(ctx.row, :suspend, %Operator{stepped_up?: true})
    assert {:ok, %{state: "renamed"}} = run(ctx.row, :rename, %Operator{})
    assert {:ok, %{state: "suspended"}} = run(ctx.row, :suspend, ctx.admin)
    assert {:error, %Ash.Error.Forbidden{}} = run(ctx.row, :rename, ctx.plain)
  end
end
