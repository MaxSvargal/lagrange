defmodule LagrangeWeb.Components.Studio.CapabilityTierTest do
  @moduledoc """
  The tier is a total function of one width, and what it withholds it states
  (FR-008a, FR-008b, FR-009, SC-015, SC-016).

  ## Where the expected values come from

  The threshold (**1024 px**) and each tier's capabilities are transcribed
  from `spec.md`, not from the module under test: below the threshold the
  surface is for viewing and the contextual inspector; canvas manipulation
  is offered only at or above it (`studio/FR-537`).

  Everything else is asserted as a *property*, because restating
  `width >= 1024` proves only that a line was copied. The properties rule out
  a tier that **latches** (offers editing once and never withdraws it), one
  that **accumulates** (depends on the sequence of widths), and one that is
  **partial** (raises or returns something else at an untried width).

  ## Why the capability list is checked twice

  The "is exactly what the spec places in each tier" test fixes membership
  against the spec; the statement tests require the rendered text to name
  **every** member of `unavailable/1`. Together, a new gated capability cannot
  be added without one of them failing.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.CapabilityTier

  # spec.md § Clarifications and FR-008b. Transcribed, not derived.
  @spec_threshold_px 1024
  @spec_viewing ~w(navigation projects conversations run_progress previews inspector)a
  @spec_editing ~w(canvas)a

  describe "the threshold" do
    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/width-spec-names"
    test "is the width the spec names" do
      assert CapabilityTier.editing_threshold_px() == @spec_threshold_px
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/375px-supported-admits-viewing"
    test "375px is supported and admits viewing" do
      assert CapabilityTier.minimum_supported_px() == 375
      assert CapabilityTier.for_width(375) == :viewing
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/boundary-threshold-not-pixel-either"
    test "the boundary is at the threshold and not one pixel either side" do
      assert CapabilityTier.for_width(@spec_threshold_px - 1) == :viewing
      assert CapabilityTier.for_width(@spec_threshold_px) == :editing
      assert CapabilityTier.for_width(@spec_threshold_px + 1) == :editing
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/total-over-width-display-report"
    property "is total over every width a display can report" do
      check all(width <- integer(1..16_384)) do
        assert CapabilityTier.for_width(width) in [:viewing, :editing]
      end
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/never-withdraws-editing-window-gets"
    property "never withdraws editing as the window gets wider" do
      # Monotonicity. A tier that flipped back at some wider width would satisfy
      # both boundary assertions above and still be wrong.
      check all(
              narrow <- integer(1..16_384),
              extra <- integer(0..16_384)
            ) do
        if CapabilityTier.for_width(narrow) == :editing do
          assert CapabilityTier.for_width(narrow + extra) == :editing
        end
      end
    end
  end

  describe "the capability set" do
    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/exactly-what-spec-places-tier"
    test "is exactly what the spec places in each tier" do
      by_tier =
        CapabilityTier.capabilities()
        |> Enum.group_by(& &1.tier, & &1.id)
        |> Map.new(fn {tier, ids} -> {tier, Enum.sort(ids)} end)

      assert by_tier == %{
               viewing: Enum.sort(@spec_viewing),
               editing: Enum.sort(@spec_editing)
             }
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/names-capability-once"
    test "names every capability once" do
      ids = Enum.map(CapabilityTier.capabilities(), & &1.id)
      assert ids == Enum.uniq(ids)
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/capability-carries-requirement-comes"
    test "every capability carries a requirement it comes from" do
      for capability <- CapabilityTier.capabilities() do
        assert capability.requirement =~ ~r/^FR-\d/,
               "#{capability.id} names no requirement; a capability nobody asked for cannot be argued about"

        assert is_binary(capability.label) and capability.label != ""
      end
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/viewing-tier-available-tier-fr"
    test "the viewing tier is available at every tier (FR-008a)" do
      for id <- @spec_viewing, tier <- [:viewing, :editing] do
        assert CapabilityTier.available?(id, tier),
               "#{id} is a viewing-tier capability and must be reachable at #{tier}"
      end
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/editing-tier-available-only-above"
    test "the editing tier is available only above the threshold (FR-008b)" do
      for id <- @spec_editing do
        refute CapabilityTier.available?(id, :viewing)
        assert CapabilityTier.available?(id, :editing)
      end
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/unknown-capability-raises-rather-reporting"
    test "an unknown capability raises rather than reporting unavailable" do
      # Returning `false` would render a statement about a capability that does
      # not exist; returning `true` would gate nothing. Neither is visible.
      assert_raise ArgumentError, ~r/unknown capability :canvass/, fn ->
        CapabilityTier.available?(:canvass, :editing)
      end
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/unavailable-1-exactly-complement-available"
    test "unavailable/1 is exactly the complement of available?/2" do
      for tier <- [:viewing, :editing] do
        expected =
          CapabilityTier.capabilities()
          |> Enum.reject(&CapabilityTier.available?(&1.id, tier))
          |> Enum.map(& &1.id)

        assert Enum.map(CapabilityTier.unavailable(tier), & &1.id) == expected
      end

      assert CapabilityTier.unavailable(:editing) == []
      assert CapabilityTier.unavailable(:viewing) != []
    end
  end

  describe "the statement (FR-009)" do
    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/names-capability-tier-withholds"
    test "names every capability the tier withholds" do
      html = render_tier(:viewing, 375)

      # Guard. Every assertion below is inside a comprehension, and a
      # comprehension over an empty list asserts nothing while reporting a pass.
      assert CapabilityTier.unavailable(:viewing) != []

      # Not "contains the two strings someone typed": iterated over the list the
      # gate itself reads, so a third gated capability that nobody mentions in
      # the statement fails here.
      for capability <- CapabilityTier.unavailable(:viewing) do
        assert html =~ capability.label,
               """
               The tier withholds #{capability.id} and the statement does not name it.

               FR-009 requires unavailability to be stated, not inferred from an
               absent control. Statement rendered:

               #{html}
               """
      end
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/gives-threshold-current-width-reason"
    test "gives the threshold and the current width, so the reason is actionable" do
      html = render_tier(:viewing, 375)

      assert html =~ "#{CapabilityTier.editing_threshold_px()} pixels"
      assert html =~ "375 pixels"

      # Each capability is its own list item, so the statement stays legible
      # however many the tier comes to gate.
      assert CapabilityTier.unavailable(:viewing) != []

      for capability <- CapabilityTier.unavailable(:viewing) do
        assert html =~ ~s|data-capability="#{capability.id}"|
      end
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/omits-width-rather-inventing-before"
    test "omits the width rather than inventing one before the client reports" do
      html = render_tier(:viewing, nil)

      assert html =~ "#{CapabilityTier.editing_threshold_px()} pixels"
      refute html =~ "This window is"
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/says-nothing-nothing-withheld"
    test "says nothing when nothing is withheld" do
      html = render_tier(:editing, 1440)

      refute html =~ "tier-reason"

      for capability <- CapabilityTier.capabilities() do
        refute html =~ capability.label,
               "#{capability.id} is available at :editing and must not be reported as withheld"
      end
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/live-region-present-both-tiers"
    test "the live region is present in both tiers" do
      # A region inserted at the moment its content appears is announced
      # unreliably. Rendering it only when there is something to say is the
      # obvious implementation and the broken one.
      for {tier, width} <- [{:viewing, 375}, {:editing, 1440}] do
        assert render_tier(tier, width) =~ ~s|role="status"|,
               "no live region at #{tier}"
      end
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/polite-rather-interruption"
    test "is polite rather than an interruption" do
      refute render_tier(:viewing, 375) =~ ~s|role="alert"|
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/resize-hook-attached-both-tiers"
    test "the resize hook is attached in both tiers" do
      # The failure this rules out: attaching the reporter to the statement, so
      # a window that reaches the editing tier stops reporting its width and can
      # never be told it has left it again.
      for {tier, width} <- [{:viewing, 375}, {:editing, 1440}] do
        html = render_tier(tier, width)

        assert html =~ ~s|phx-hook=|, "no resize hook at #{tier}"
        assert html =~ ~s|data-tier="#{tier}"|
      end
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/hook-name-rewritten-fully-qualified"
    test "the hook name is rewritten to a fully-qualified one at compile time" do
      # A colocated hook is written as `.ViewportReporter` and must reach the
      # client as the name the manifest exports. If this ever renders the bare
      # dotted form, the hook is in the bundle under a name nothing looks up and
      # the resize half silently stops working -- with every assertion above
      # still green.
      html = render_tier(:viewing, 375)

      assert html =~ ~s|phx-hook="LagrangeWeb.Shell.CapabilityTier.ViewportReporter"|,
             "hook attribute was not rewritten:\n#{html}"
    end
  end

  defp render_tier(tier, width_px) do
    render_component(&CapabilityTier.capability_tier/1, tier: tier, width_px: width_px)
  end
end
