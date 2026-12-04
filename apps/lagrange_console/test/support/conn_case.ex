defmodule LagrangeConsoleWeb.ConnCase do
  @moduledoc "The console's conn case over the platform's test repo; every page opens with a bare conn (`monitoring-console/FR-032`)."
  use LagrangeTestKit.ConnCase,
    repo: Lagrange.Platform.TestRepo,
    endpoint: LagrangeConsoleWeb.Endpoint,
    context: {LagrangeConsoleWeb.ConnCase, :context},
    imports: false

  using do
    quote do
      @endpoint LagrangeConsoleWeb.Endpoint

      use LagrangeConsoleWeb, :verified_routes
      import Plug.Conn
      import Phoenix.ConnTest
      import Phoenix.LiveViewTest
    end
  end

  @doc false
  def context(_tags), do: %{conn: Phoenix.ConnTest.build_conn()}
end
