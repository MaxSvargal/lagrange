defmodule Axonn.Metering.DenominationTest do
  @moduledoc """
  Consumption and the ceilings it is judged against are denominated in one
  stated unit, and a mismatch is refused rather than compared (`FR-051`, spec
  Open Questions).

  ## The decision this asserts

  **USD, minor-unit-free `:decimal`, closed at a single member.** The only cost
  path is the delegated CLI's `total_cost_usd`, which
  `Axonn.ModelAccess.Consumption.record_delegated/3` pairs with the literal `"USD"`. A second
  denomination would need a conversion rate, a rate source and a rate-as-of
  timestamp on every row, none of which exist.

  ## Why this is not merely tidiness

  ⚠️ An amount compared across denominations is wrong by roughly 150x (JPY
  against USD), silently: two `Decimal`s compare fine without reading
  `currency`.

  `currency` labels every `ConsumptionRecord.amount`, which `FR-029` sums into
  an invoice. Tested: the denomination is closed at one member, `nil` does not
  answer "supported", and the writing path names no second currency (the
  load-bearing assertion).

  It does not claim multiple currencies or a conversion: exactly one
  denomination is supported and anything else is refused at the boundary.
  """
  use Axonn.Platform.DataCase, async: true
  # guards: 5d97cbd29, a ceiling in another currency was compared as if it were USD

  alias Axonn.Metering.Denomination

  describe "🔒 the denomination is stated and closed (T074)" do
    test "exactly one denomination is supported, and it is USD" do
      assert Denomination.supported() == ["USD"], """
      The denomination is closed at one member on purpose. Adding a second
      requires a conversion rate, a rate source, and a rate-as-of timestamp on
      every row -- none of which exist. See the moduledoc.
      """

      assert Denomination.default() == "USD"
    end

    test "an unstated denomination is not supported, and nil is not the default" do
      # ⚠️ Asserted on the function, not through a resource: the column is
      # `null: false`, so no resource reaches this branch.
      #
      # The guard is defence for a row the constraint could not reach, so it is
      # tested where it is reachable.
      #
      # mutant: flip the `nil` clause to `true` -> red here only.
      refute Denomination.supported?(nil), """
      an unstated denomination answered "supported". A null currency is the
      case that makes a mismatch undetectable downstream -- it must not be
      quietly treated as the default.
      """

      refute Denomination.supported?("")
      refute Denomination.supported?(:USD), "an atom is not a currency string"
      refute Denomination.supported?("usd"), "the comparison is exact, not case-folded"
      refute Denomination.supported?("JPY")
      assert Denomination.supported?("USD")
    end

    test "the code path that writes cost agrees with the stated denomination" do
      # ⚠️ Read from the writing path's own source rather than restated. A
      # constant in this test would keep passing after the writing path changed,
      # and the divergence would then show up as a mis-enforced spend limit.
      # Pricing lives in `Axonn.ModelAccess.Consumption.record_delegated/3`.
      #
      # The currency literal is asserted to be the only three-letter currency
      # literal in the module: a second denomination in the writing path is what
      # would make the single-denomination decision false.
      source = File.read!("lib/axonn/model_access/consumption.ex")

      assert source =~ ~s("USD"), """
      consumption.ex no longer writes "USD" as the currency of reported cost. The
      denomination decision (T074) rests on the delegated path producing USD; if
      that changed, the decision must be revisited rather than this test edited.
      """

      currencies =
        ~r/"[A-Z]{3}"/
        |> Regex.scan(source)
        |> List.flatten()
        |> Enum.uniq()

      assert currencies == [~s("USD")], """
      consumption.ex names a currency other than USD: #{inspect(currencies)}. The
      denomination is closed at one member precisely because there is no
      conversion rate, rate source, or rate-as-of timestamp anywhere in the
      ledger -- a second denomination in the writing path means `SUM(amount)`
      adds two currencies together, which is the same MEASURED ~150x error the
      moduledoc records against a ceiling.
      """
    end
  end
end
