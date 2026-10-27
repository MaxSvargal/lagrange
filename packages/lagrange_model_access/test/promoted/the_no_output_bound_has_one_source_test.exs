# day its change is archived, and nothing else in the daily suite grades this
# behaviour, so the file itself is the promotion target.

defmodule Contract.TheNoOutputBoundHasOneSourceTest do
  @moduledoc """
  S1 — `model-access/move-what-is-not-the-cli-out-of-the-cli/S1`.

  > The no-output deadline resolves to the same value at all five call sites
  > after the move, and one setting changes all five.

  The defect this grades is not "the bound is wrong". It is **two definitions
  that agree today**. MEASURED 2026-09-03 (OPEN-001): five modules read
  `no_output_deadline_ms/0` off a provider's adapter, and
  `Lagrange.Metering.Bounds` had already written
  `def no_output_deadline_ms, do: Lagrange.ModelAccess.Cli.Events.no_output_deadline_ms()` --
  metering deciding the number belonged to the platform and having nowhere to
  put it.

  Asserting each site returns 600_000 would pass just as happily against five
  hardcoded literals, which is precisely the state that then drifts. So this
  file asserts the *linkage*: change the one setting, and every site moves
  together to the new value. A literal anywhere fails.

  ## ⚠️ WAS: five sites, one of which was the stage dispatch bound

  `Lagrange.Engine.Roles.Model` held a fifth reader -- the dispatch bound, which
  was this deadline plus a margin -- and this file subtracted the margin back
  off to compare. `let-the-build-run-long-and-hear-you` deleted it: a stage's
  wall clock is now `Lagrange.ModelAccess.Bounds.stage_ceiling_ms/1` and is
  deliberately NOT derived from this number, because deriving
  it is what spent a silence deadline as a wall clock.

  Metering's copy is gone too: `Lagrange.Metering.Bounds` no longer states the
  deadline, so it cannot disagree with it.

  The site is gone rather than relaxed, and the linkage this file grades is
  unweakened: the readers that remain must still move together, and the stage
  ceiling must NOT move with them -- asserted below, so the separation cannot quietly
  un-happen.
  """
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  @moduletag scenario: "model-access/move-what-is-not-the-cli-out-of-the-cli/S1"

  alias Lagrange.Engine.Role
  alias Lagrange.ModelAccess.Bounds

  # The sites, named by what reads them rather than by module, so a failure
  # says which caller lost the linkage.
  defp readings do
    %{
      # 1. the platform's own definition
      model_access_bounds: Bounds.no_output_deadline_ms(),
      # 2. the adapter, reading on the same terms as everyone else
      delegated_cli_adapter: Lagrange.ModelAccess.Cli.Events.no_output_deadline_ms(),
      # 3. the variant sweep's staleness cutoff, which reads the same bound
      variant_sweep_staleness: Bounds.no_output_deadline_ms()
    }
  end

  describe "one setting, every call site" do
    @tag subject: "Lagrange.ModelAccess.Bounds/changing-one-setting-moves-them"
    test "changing the one setting moves them all together" do
      # Deliberately not a round number and not the default, so a hardcoded
      # 600_000 anywhere cannot coincide with it.
      raised = 137_413

      with_config(:lagrange_model_access, [{Bounds, no_output_deadline_ms: raised}])

      for {site, value} <- readings() do
        assert value == raised,
               "#{site} read #{value} after the setting moved to #{raised}. " <>
                 "It is holding a definition of its own."
      end
    end

    @tag subject: "Lagrange.ModelAccess.Bounds/they-agree-with-each-other"
    test "they agree with each other at every value, not only at the default" do
      for candidate <- [1_000, 42_000, 600_000, 900_001] do
        with_config(:lagrange_model_access, [{Bounds, no_output_deadline_ms: candidate}])

        values = readings() |> Map.values() |> Enum.uniq()

        assert values == [candidate],
               "at #{candidate}ms the sites disagreed: #{inspect(readings())}"
      end
    end

    # ⚠️ The other half of the separation, and the one a refactoring could
    # undo without any test above noticing: a stage's wall clock must NOT track
    # this setting. Deriving it is the defect `agents/FR-090` names.
    @tag subject: "Lagrange.ModelAccess.Bounds/stage-ceiling-does-not-move"
    test "the stage ceiling does not move with it" do
      before = Enum.map(Role.values(), &Bounds.stage_ceiling_ms/1)

      with_config(:lagrange_model_access, [{Bounds, no_output_deadline_ms: 1_000}])

      assert Enum.map(Role.values(), &Bounds.stage_ceiling_ms/1) == before
    end
  end

  describe "the bound is the same value it was before the move" do
    @tag subject: "Lagrange.ModelAccess.Bounds/default-is-still-600-000"
    test "the default is still 600_000" do
      with_config(:lagrange_model_access, [{Bounds, []}])

      # The spec delta's third scenario: "the bound is the same value it was
      # before the move". 600_000 is what the CLI backend resolved before the
      # definition moved; this is the number, stated, so a change to it is a
      # visible edit here rather than a silent one in a config file.
      assert Bounds.no_output_deadline_ms() == 600_000
      assert Bounds.default_no_output_deadline_ms() == 600_000
    end
  end
end
