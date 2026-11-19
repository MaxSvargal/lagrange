defmodule Lagrange.Observability.AgentMainTest do
  @moduledoc "The release entry point refuses a missing token or URL without raising (`observability/FR-016`)."
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Observability.Agent
  alias LagrangeTestKit.Env

  test "a missing token returns an error" do
    Env.with_env(LAGRANGE_OBSERVE_TOKEN: nil, LAGRANGE_OBSERVE_URL: nil)

    assert capture_io(:stderr, fn ->
             assert {:error, "LAGRANGE_OBSERVE_TOKEN is not set"} =
                      Agent.main(["--to", "http://x"])
           end) =~ "LAGRANGE_OBSERVE_TOKEN"
  end

  test "a missing --to returns an error" do
    Env.with_env(LAGRANGE_OBSERVE_TOKEN: "t", LAGRANGE_OBSERVE_URL: nil)

    capture_io(:stderr, fn ->
      assert {:error, "--to URL is required"} = Agent.main([])
    end)
  end

  test "an unknown option returns an error" do
    capture_io(:stderr, fn -> assert {:error, _} = Agent.main(["--bogus"]) end)
  end
end
