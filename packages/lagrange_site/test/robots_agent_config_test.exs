defmodule LagrangeSite.RobotsAgentConfigTest do
  @moduledoc "The crawler's user-agent token comes from `config :lagrange_site, :robots_agent`."
  # guards: LagrangeSite.Robots
  # Sync: app_env -- the test writes the :lagrange_site application env.
  use ExUnit.Case, async: false

  alias LagrangeSite.Robots

  setup do
    found = Application.fetch_env(:lagrange_site, :robots_agent)

    on_exit(fn ->
      case found do
        {:ok, value} -> Application.put_env(:lagrange_site, :robots_agent, value)
        :error -> Application.delete_env(:lagrange_site, :robots_agent)
      end
    end)
  end

  test "a configured token is the agent" do
    Application.put_env(:lagrange_site, :robots_agent, "acme-reader")
    assert Robots.agent() == "acme-reader"
  end

  test "with no token configured the agent is lagrange-reference" do
    Application.delete_env(:lagrange_site, :robots_agent)
    assert Robots.agent() == "lagrange-reference"
  end
end
