defmodule LagrangeAdminKit.ConnCase do
  @moduledoc """
  The kit's conn case (`testing/FR-069`): the test kit's `LagrangeTestKit.ConnCase`
  over the platform's test repo, through the endpoint the kit is mounted on,
  with the `signed_in: :operator` session.
  """
  use Boundary, top_level?: true, deps: [LagrangeAdminWeb.OperatorFixtures]

  use LagrangeTestKit.ConnCase,
    repo: Lagrange.Platform.TestRepo,
    endpoint: LagrangeAdminKit.TestEndpoint,
    context: {LagrangeAdminKit.ConnCase, :context},
    imports: false

  using do
    quote do
      @endpoint LagrangeAdminWeb.endpoint()

      use LagrangeAdminWeb, :verified_routes
      use Oban.Testing, repo: Lagrange.Platform.TestRepo
      import Phoenix.VerifiedRoutes, only: [sigil_p: 2]

      import Plug.Conn
      import Phoenix.ConnTest
      import LagrangeTestKit.Config, only: [with_config: 2]
    end
  end

  @doc false
  def context(tags),
    do:
      signed_in(
        Lagrange.TestKit.Context.build(tags, %{conn: Phoenix.ConnTest.build_conn()}),
        tags
      )

  defp signed_in(context, %{signed_in: :operator}) do
    context = Lagrange.TestKit.Context.build(%{given: [:operator]}, context)
    %{context | conn: LagrangeAdminWeb.OperatorFixtures.sign_in(context.conn, context.operator)}
  end

  defp signed_in(_context, %{signed_in: role}) when not is_nil(role),
    do:
      raise(
        ArgumentError,
        "signed_in: #{inspect(role)} is not a role here; the known role is :operator"
      )

  defp signed_in(context, _tags), do: context
end
