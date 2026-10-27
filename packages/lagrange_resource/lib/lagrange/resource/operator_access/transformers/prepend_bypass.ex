defmodule Lagrange.Resource.OperatorAccess.Transformers.PrependBypass do
  @moduledoc """
  Puts the platform-admin bypass, then the operator bypass (the configured
  `operator_check`), at the **front** of the adopting resource's `policies`
  block, with the step-up policy (`step_up_check`) for its `sensitive_actions`
  between the two, and adds the configured `audit_change` as a global change on
  every create, update and destroy action. Each is the kernel's wrapper, which reads
  `config :lagrange_resource, :operator_access` when it runs (`platform/FR-004`),
  so a resource names no host module at compile time.

  ⚠️ `type: :prepend` is the whole mechanism: a bypass at the back comes after the
  tenant filter, and the admin reads nothing (see `Lagrange.Resource.OperatorAccess`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @doc false
  # Ahead of everything, so the entity is in place before any transformer that
  # reads the policy list -- `Lagrange.Resource.Verifiers.TenantIsolation` grades
  # the policies a resource ends up with, not the ones it typed.
  def before?(_), do: true

  @doc false
  def transform(dsl) do
    # Prepended in reverse, so the platform-admin bypass ends up first, the
    # step-up policy second and the operator bypass third, all ahead of the
    # resource's own policies. The step-up policy must precede the operator
    # bypass: a bypass that authorizes ends evaluation, and the policy after it
    # is never reached.
    dsl =
      dsl
      |> prepend_bypass({Lagrange.Resource.Checks.ActorIsOperator, []})
      |> prepend_step_up(Transformer.get_option(dsl, [:operator_access], :sensitive_actions, []))
      |> prepend_bypass(
        {Ash.Policy.Check.ActorAttributeEquals, [attribute: :platform_admin?, value: true]}
      )
      |> add_audit()

    {:ok, dsl}
  end

  # A global change rather than one per action: it reaches the default actions
  # and any action added later without this transformer knowing them.
  defp add_audit(dsl) do
    {:ok, audit} =
      Transformer.build_entity(Ash.Resource.Dsl, [:changes], :change,
        change: Lagrange.Resource.Changes.Audit,
        on: [:create, :update, :destroy]
      )

    Transformer.add_entity(dsl, [:changes], audit)
  end

  defp prepend_step_up(dsl, []), do: dsl

  defp prepend_step_up(dsl, actions) do
    {:ok, forbid} =
      Transformer.build_entity(Ash.Policy.Authorizer, [:policies, :policy], :forbid_unless,
        check: {Lagrange.Resource.Checks.RecentSecondFactor, []}
      )

    {:ok, always} =
      Transformer.build_entity(Ash.Policy.Authorizer, [:policies, :policy], :authorize_if,
        check: {Ash.Policy.Check.Static, [result: true]}
      )

    {:ok, policy} =
      Transformer.build_entity(Ash.Policy.Authorizer, [:policies], :policy,
        condition: [
          {Ash.Policy.Check.Action, [action: actions]},
          {Lagrange.Resource.Checks.ActorIsOperator, []}
        ],
        policies: [forbid, always]
      )

    Transformer.add_entity(dsl, [:policies], policy, type: :prepend)
  end

  defp prepend_bypass(dsl, condition) do
    {:ok, always} =
      Transformer.build_entity(Ash.Policy.Authorizer, [:policies, :policy], :authorize_if,
        check: {Ash.Policy.Check.Static, [result: true]}
      )

    {:ok, bypass} =
      Transformer.build_entity(Ash.Policy.Authorizer, [:policies], :bypass,
        condition: [condition],
        policies: [always]
      )

    Transformer.add_entity(dsl, [:policies], bypass, type: :prepend)
  end
end
