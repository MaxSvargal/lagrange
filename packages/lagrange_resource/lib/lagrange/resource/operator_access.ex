defmodule Lagrange.Resource.OperatorAccess do
  @moduledoc """
  The two bypasses that let a platform admin, and an enabled operator, read
  every tenant's rows. A resource adopts them as an extension:

      use Ash.Resource,
        domain: MyApp.Catalog,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Lagrange.Resource.OperatorAccess]

  The bypass arrives as if written first in the `policies` block:

      bypass actor_attribute_equals(:platform_admin?, true) do
        authorize_if(always())
      end

      bypass OperatorCheck do
        authorize_if(always())
      end

  `OperatorCheck` is the `operator_check` of
  `config :lagrange_resource, :operator_access`; the platform's matches an
  enabled operator struct, never a key an actor carries.

  ⚠️ A transformer, not a `Spark.Dsl.Fragment`: a fragment's policies land
  after the resource's own, and a trailing bypass leaves an admin reading 0
  rows. Adoption is explicit per resource: some `Lagrange.Resource` adopters
  must not gain an operator bypass.
  """
  @moduledoc tier: :extension

  @operator_access %Spark.Dsl.Section{
    name: :operator_access,
    describe: "How operators reach this resource.",
    examples: [
      """
      operator_access do
        sensitive_actions [:suspend, :offboard]
      end
      """
    ],
    schema: [
      sensitive_actions: [
        type: {:list, :atom},
        default: [],
        doc: """
        Actions an operator may run only within 10 minutes of confirming a
        TOTP code (`operators/FR-008`). The transformer puts
        `forbid_unless` the configured `step_up_check` for operator actors
        ahead of the operator bypass.
        """
      ]
    ]
  }

  use Spark.Dsl.Extension,
    sections: [@operator_access],
    transformers: [Lagrange.Resource.OperatorAccess.Transformers.PrependBypass]
end
