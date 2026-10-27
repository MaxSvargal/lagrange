defmodule Lagrange.Promoted.DeriveSurfaceTestsFromDeclarations.PortConformanceTest do
  @moduledoc """
  `verification/FR-037/S1` -- every port the engine binds, and every
  platform port, has a conformance suite run against its fake on every
  push and against its real adapter on every push (`:every_push`, when
  it needs only Postgres) or in a tier `docs/agents/testing.md` names.
  `verification/FR-037/S2` -- a port with no suite is named.

  The engine's ports are read from the source, `Binding.impl(:key)` under
  `apps/axonn/lib` and `packages/*/lib`, not from the registry under test.
  """
  use ExUnit.Case, async: true

  @registry Lagrange.Ports.Conformance
  @root Path.expand("../../../../..", __DIR__)
  @platform [:agent_runs, :design, :hosting, :tools]
  @excluded ~w(integration_cli integration_caddy integration_docker integration_reference playwright production_host soak)

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_engine, [
      {@registry, root: @root, suites: ["{apps,packages}/*/test/**/*_test.exs"]}
    ])

    :ok
  end

  defp bound_ports do
    for lib <- ["apps/axonn/lib", "packages/*/lib"],
        path <- Path.wildcard(Path.join([@root, lib, "**/*.ex"])),
        [_, key] <- Regex.scan(~r/Binding\.(?:impl|call)\(:(\w+)/, File.read!(path)),
        uniq: true,
        do: String.to_atom(key)
  end

  defp tiers do
    testing = File.read!(Path.join(@root, "docs/agents/testing.md"))
    for [_, tier] <- Regex.scan(~r/^\| `:(\w+)` \|/m, testing), do: tier
  end

  @tag scenario: "verification/FR-037/S1"
  @tag subject: "verification/FR-037/S1/each-port-has-a-fake-suite-on"
  test "each port has a fake suite on every push and a live suite in a tier" do
    ports = @registry.ports()
    keys = Enum.map(ports, & &1.port)
    bound = bound_ports()

    assert :harness in bound
    for port <- bound ++ @platform, do: assert(port in keys, "#{port} has no conformance entry")

    for entry <- ports do
      fake = File.read!(Path.join(@root, entry.fake))

      for tag <- @excluded do
        refute fake =~ ~r/@moduletag[^\n]*:#{tag}\b/,
               "#{entry.fake} is tagged #{tag}, so it does not run on every push"
      end

      case entry do
        %{live: nil, reason: reason} ->
          assert is_binary(reason) and reason != "",
                 "#{entry.port} has no live suite and no reason"

        %{live: live, tier: tier} ->
          assert File.exists?(Path.join(@root, live))

          assert tier == :every_push or to_string(tier) in tiers(),
                 "#{entry.port}'s tier #{tier} is neither :every_push nor in testing.md"
      end
    end
  end

  @tag scenario: "verification/FR-037/S2"
  @tag subject: "verification/FR-037/S2/a-port-with-no-suite-is-named"
  test "a port with no suite is named" do
    assert @registry.missing([:harness]) == []
    assert @registry.missing([:harness, :no_such_port]) == [:no_such_port]
  end
end
