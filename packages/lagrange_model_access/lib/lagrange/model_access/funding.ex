defmodule Lagrange.ModelAccess.Funding do
  @moduledoc """
  Who paid for a model invocation. The CLI adapter observes it from
  `apiKeySource`; these terms are defined here so they exist with no adapter.

  Collapsing any two terms attributes spend to someone who did not pay it.

    * `:platform` -- the platform injected its own credential.
    * `:tenant` -- the platform injected a credential the tenant supplied.
      Observed the same as `:platform`; only `injected_as` tells them apart.
    * `:harness_supplied` -- the harness held a credential the platform never
      supplied.
    * `:unfunded` -- `apiKeySource: "none"` with no platform OAuth token in
      the launch: no key, the host spent a subscription's quota. `"none"` is
      non-nil but means no key. With the token in the launch it is `:platform`
      or `:tenant` (`metering/FR-030`).
    * `:unknown` -- nothing was observed. Never a guessed default.

  The ledger's `funding_source` has no `:unknown`;
  `Lagrange.ModelAccess.Consumption.record_delegated/3` maps each term, so a new term here
  needs a clause there.
  """
  @moduledoc tier: :internal

  @sources [:platform, :tenant, :harness_supplied, :unfunded, :unknown]

  @typedoc "Who paid for one model invocation, or that it is not known."
  @type source :: :platform | :tenant | :harness_supplied | :unfunded | :unknown

  @typedoc """
  Which party the platform injects a credential on behalf of. Only an
  injected credential can be attributed to a payer.
  """
  @type injected_as :: :platform | :tenant

  @doc "Every funding source the platform can record, enumerable at runtime."
  @spec sources() :: [source(), ...]
  def sources, do: @sources

  @doc "Whether `term` is one of the declared funding sources. The set is closed."
  @spec source?(term()) :: boolean()
  def source?(term), do: term in @sources

  @doc """
  The two sources an injected credential can be attributed to, for
  validating `injected_as`: the harness reports the channel, never the payer.
  """
  @spec injectable_sources() :: [injected_as(), ...]
  def injectable_sources, do: [:platform, :tenant]

  @doc "The source recorded when nothing was observed."
  @spec unknown() :: :unknown
  def unknown, do: :unknown
end
