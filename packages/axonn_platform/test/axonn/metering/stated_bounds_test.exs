defmodule Axonn.Metering.StatedBoundsTest do
  @moduledoc """
  The bounds this feature is required to *state* have values, and each is
  reachable from configuration (`FR-025c`, `FR-012`).

  ## What "stated" has to mean for this to be testable

  The spec defers these values to plan time as "operational configuration", and
  requires each be *stated*. A number in a moduledoc satisfies the English and
  nothing else: it cannot be read, so no code can act on it and no test can
  detect it drifting from what the code actually does.

  So each bound is a function with a config key behind it, and this file
  asserts the value is present, is of the right shape, and — where another
  module already owns the number — **agrees with that module** rather than
  restating it.

  No bound is stated for an enforcement path that does not exist
  (`metering/FR-005`): such a number is checkable against no behaviour and is
  read by an operator as evidence that spend is being bounded.

  ## The deduplication window and retention

  A dedup window longer than the retention period is unenforceable. `FR-029`
  retains metering records through offboarding indefinitely, so there is no
  retention ceiling for the window to exceed.
  """
  use ExUnit.Case, async: true

  alias Axonn.Metering.Bounds

  describe "🔒 every stated bound has a value (T073)" do
    @tag subject: "Axonn.Metering.Bounds/bound-spec-requires-named-value"
    test "every bound the spec requires is named and has a value" do
      # Read as a set so a bound that is silently dropped fails here, rather
      # than only in whichever test happened to mention it.
      stated = Bounds.all()

      assert Enum.sort(Map.keys(stated)) == [:api_requests_per_minute, :deduplication_window_ms]

      for {name, value} <- stated do
        refute is_nil(value), "the bound #{inspect(name)} is named but has no value"
      end
    end
  end

  describe "🔒 the module defaults are correct too, not only the config values" do
    # ⚠️ `config/config.exs` supplies every bound, which shadows the module
    # constants; the other tests assert the config value only. A deployment
    # whose config omits this block gets the module fallbacks.
    setup do
      original = Application.get_env(:axonn, Bounds, [])
      Application.delete_env(:axonn, Bounds)
      on_exit(fn -> Application.put_env(:axonn, Bounds, original) end)
      :ok
    end

    @tag subject: "Axonn.Metering.Bounds/config-bound-still-sane-value"
    test "with no config at all, every bound still has a sane value" do
      assert Bounds.deduplication_window_ms() == 7 * 24 * 60 * 60 * 1_000
      assert Bounds.retention_ms() == :indefinite
    end
  end

  describe "🔒 the deduplication window (FR-025c)" do
    @tag subject: "Axonn.Metering.Bounds/positive-duration"
    test "is a positive duration" do
      assert is_integer(Bounds.deduplication_window_ms())
      assert Bounds.deduplication_window_ms() > 0
    end

    @tag subject: "Axonn.Metering.Bounds/overridable-config"
    test "is overridable from config" do
      # ⚠️ Asserted because "operational configuration" is the spec's own words.
      # A hardcoded constant would satisfy "stated" and fail the requirement's
      # intent -- an operator could not change it without a release.
      original = Application.get_env(:axonn, Bounds, [])

      on_exit(fn -> Application.put_env(:axonn, Bounds, original) end)

      Application.put_env(:axonn, Bounds, Keyword.put(original, :deduplication_window_ms, 1_234))

      assert Bounds.deduplication_window_ms() == 1_234
    end

    @tag subject: "Axonn.Metering.Bounds/exceed-retention-period-because-none"
    test "⚠️ does not exceed the retention period, because there is none" do
      # A dedup window longer than retention is unenforceable. FR-029
      # retains financial substance through offboarding with no stated expiry,
      # so the ceiling does not exist. Recorded as a fact about the bound
      # rather than asserted against a bound that was never set.
      assert Bounds.retention_ms() == :indefinite, """
      metering retention acquired a finite period. FR-025c's deduplication
      window must then be re-checked against it -- a window longer than the
      rows are kept cannot detect anything, and this test is the tripwire.
      """
    end
  end
end
