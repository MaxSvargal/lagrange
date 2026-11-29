defmodule Lagrange.Platform.TestSupport.InvariantGrants do
  @moduledoc "A domain whose resource declares invariants that report, that may and that refuse."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Platform.TestSupport.InvariantGrants.Grant)
  end

  defmodule Setting do
    @moduledoc false
    def enforcement(_tenant, _invariant), do: :refuse
  end

  defmodule Sink do
    @moduledoc "Sends each issue to the test named under its own key."
    @behaviour Lagrange.Resource.Invariants.Sink

    @impl Lagrange.Resource.Invariants.Sink
    def report(issue),
      do: send(Lagrange.Config.fetch_env!(:lagrange_kernel, __MODULE__), {:issue, issue})
  end

  defmodule Grant do
    @moduledoc false
    use Ash.Resource,
      domain: Lagrange.Platform.TestSupport.InvariantGrants,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Lagrange.Resource.Invariants]

    multitenancy do
      strategy(:attribute)
      attribute(:tenant_id)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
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
end
