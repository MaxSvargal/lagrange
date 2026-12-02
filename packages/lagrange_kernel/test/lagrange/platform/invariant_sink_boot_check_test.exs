defmodule Lagrange.Platform.InvariantSinkBootCheckTest do
  @moduledoc "A product whose invariants can report configures a sink (`platform/FR-128`)."
  # Sync: node_global -- the boot's `Declaration.load!/0` writes a persistent term
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.Application, as: PlatformApplication
  alias Lagrange.Platform.TestSupport.InvariantGrants
  alias Lagrange.Platform.TestSupport.InvariantGrants.{Grant, Sink}
  alias Lagrange.Product.Declaration

  setup do
    on_exit(fn -> Declaration.load!() end)
    with_config(:lagrange_kernel, ash_domains: [InvariantGrants | Lagrange.Config.ash_domains()])
  end

  @tag scenario: "platform/FR-128/S2"
  @tag subject: "platform/FR-128/S2/a-reporting-invariant-without-a-sink-stops"
  test "a reporting invariant without a sink stops the boot naming it" do
    error = assert_raise ArgumentError, fn -> PlatformApplication.check_boot!() end

    assert error.message =~ "#{inspect(Grant)}.reported"
    assert error.message =~ "#{inspect(Grant)}.by_setting"
    refute error.message =~ "#{inspect(Grant)}.refused"
    assert error.message =~ "config :lagrange_resource, Lagrange.Resource.Invariants, sink:"
  end

  @tag scenario: "platform/FR-128/S2"
  @tag subject: "platform/FR-128/S2/a-configured-sink-lets-the-boot-go-on"
  test "a configured sink lets the boot go on" do
    with_config(:lagrange_resource, [{Lagrange.Resource.Invariants, sink: Sink}])
    assert PlatformApplication.check_boot!() == :ok
  end
end
