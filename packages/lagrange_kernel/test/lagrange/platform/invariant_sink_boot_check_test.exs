defmodule Lagrange.Platform.InvariantSinkBootCheckTest do
  @moduledoc "A product whose invariants can report configures a sink (`platform/FR-128`)."
  # Sync: node_global -- the boot's `Declaration.load!/0` writes a persistent term
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.Application, as: PlatformApplication
  alias Lagrange.Product.Declaration

  defmodule Sink do
    @behaviour Lagrange.Resource.Invariants.Sink

    @impl Lagrange.Resource.Invariants.Sink
    def report(_issue), do: :ok
  end

  defmodule Setting do
    def enforcement(_tenant, _invariant), do: :refuse
  end

  defmodule Grant do
    use Ash.Resource,
      domain: Lagrange.Platform.InvariantSinkBootCheckTest.Domain,
      extensions: [Lagrange.Resource.Invariants]

    attributes do
      uuid_primary_key(:id)
      attribute(:credits_left, :integer, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read, create: :*, update: :*])
    end

    invariants do
      invariant(:reported,
        holds: expr(credits_left >= 0),
        after: [:update],
        enforce: :report,
        explain: "No credits left."
      )

      invariant(:by_setting,
        holds: expr(credits_left >= -10),
        after: [:update],
        enforce: {Setting, :enforcement},
        explain: "No credits left."
      )

      invariant(:refused,
        holds: expr(credits_left >= -20),
        after: [:update],
        enforce: :refuse,
        explain: "No credits left."
      )
    end
  end

  defmodule Domain do
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource(Grant)
    end
  end

  setup do
    on_exit(fn -> Declaration.load!() end)
    with_config(:lagrange_kernel, ash_domains: [Domain | Lagrange.Config.ash_domains()])
  end

  @tag scenario: "platform/FR-128/S2"
  @tag subject: "platform/FR-128/S2/a-reporting-invariant-without-a-sink-stops"
  test "a reporting invariant without a sink stops the boot naming it" do
    error = assert_raise ArgumentError, fn -> PlatformApplication.verify!() end

    assert error.message =~ "#{inspect(Grant)}.reported"
    assert error.message =~ "#{inspect(Grant)}.by_setting"
    refute error.message =~ "#{inspect(Grant)}.refused"
    assert error.message =~ "config :lagrange_resource, Lagrange.Resource.Invariants, sink:"
  end

  @tag scenario: "platform/FR-128/S2"
  @tag subject: "platform/FR-128/S2/a-configured-sink-lets-the-boot-go-on"
  test "a configured sink lets the boot go on" do
    with_config(:lagrange_resource, [{Lagrange.Resource.Invariants, sink: Sink}])
    assert PlatformApplication.verify!() == :ok
  end
end
