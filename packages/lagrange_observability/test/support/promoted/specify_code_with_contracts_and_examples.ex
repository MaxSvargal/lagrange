# The ledger `verification/FR-005/S1` records through. An Ash resource is
# compiled with the support tree, before protocols are consolidated: defined
# in the test file, its Inspect implementation would have no effect and warn.
defmodule Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.Fx.Checks do
  @moduledoc false
  def balance_dropped?(record, changeset) do
    record.balance == changeset.data.balance - Ash.Changeset.get_argument(changeset, :amount)
  end
end

defmodule Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.Fx.Move do
  @moduledoc false
  use Ash.Resource.Change

  def change(changeset, opts, _context) do
    amount = Ash.Changeset.get_argument(changeset, :amount)

    Ash.Changeset.force_change_attribute(
      changeset,
      :balance,
      changeset.data.balance + opts[:sign] * amount
    )
  end
end

defmodule Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.Fx.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    allow_unregistered?(true)
  end
end

defmodule Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.Fx.Ledger do
  @moduledoc false
  alias Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.Fx

  use Ash.Resource,
    domain: Fx.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [Lagrange.Resource.Verification]

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:balance, :integer, allow_nil?: false, default: 0, public?: true)
  end

  actions do
    defaults([:read, create: [:balance]])

    update :withdraw_broken do
      require_atomic?(false)
      argument(:amount, :integer, allow_nil?: false, constraints: [min: 1])
      change({Fx.Move, sign: 1})
    end
  end

  verification do
    outcomes(:withdraw_broken, [:ok])
    ensures(:withdraw_broken, {Fx.Checks, :balance_dropped?})
  end
end
