defmodule LagrangeWeb.Components.Studio.CapabilityTierStateTest do
  @moduledoc """
  The tier is a presentation filter over retained state, and its transitions are
  observable (FR-009, SC-016, Principle VII).

  ## SC-016: no edit is lost when a viewport crosses the editing threshold

  What is exercised is that the transition itself destroys nothing:
  `assign_tier/2` crosses in both directions and the entire remaining assigns
  map must come out identical.

  ⚠️ The whole map minus the two assigns the module owns, not a hand-picked
  field: a test naming one assign passes for an implementation that drops
  every other one.

  ## Why the telemetry assertions are about what is *not* emitted

  "Did it emit" is satisfiable by emitting always; the silences carry weight:

    * a resize **within** a tier emits nothing, or crossings become uncountable;
    * the first width a socket learns is not a crossing.

  `:established` belongs to `on_mount/4`, the only caller that knows whether
  this is a live session; `AxonnWeb.ViewportProbeTest` asserts it.

  Handlers are global, so each test tags its socket with a unique `project_id`
  and ignores events carrying anyone else's -- otherwise `async: true` would
  make these tests each other's flakes.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  import Phoenix.Component, only: [assign: 3]

  alias LagrangeWeb.Shell.CapabilityTier
  alias LagrangeWeb.Shell.Live.CapabilityTier, as: TierHook

  # The declared list, not an inline literal, so a
  # renamed event cannot silently stop being watched here.
  @events CapabilityTier.events()

  @narrow 375
  @wide 1440

  setup do
    marker = "marker-#{System.unique_integer([:positive])}"
    parent = self()
    handler = "capability-tier-#{marker}"

    :telemetry.attach_many(
      handler,
      @events,
      fn event, measurements, metadata, _config ->
        if metadata.project_id == marker do
          send(parent, {:tier_telemetry, List.last(event), measurements, metadata})
        end
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)

    %{marker: marker, socket: assign(%Phoenix.LiveView.Socket{}, :project_id, marker)}
  end

  @tag subject: "platform/FR-094/capability-tier-metrics-name-its-events"
  test "each metric names an event of events/0" do
    assert Enum.uniq(Enum.map(CapabilityTier.metrics(), & &1.event_name)) -- @events == []
  end

  describe "crossing the threshold (SC-016)" do
    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/preserves-assign-module-not-own"
    test "preserves every assign the module does not own", %{socket: socket} do
      before =
        socket
        |> assign(:draft_request, "build me a landing page")
        |> assign(:attachments, [%{name: "brief.md"}])
        |> assign(:staged_property_change, %{font_size: "16px"})
        |> TierHook.assign_tier(@wide)

      after_round_trip =
        before
        |> TierHook.assign_tier(@narrow)
        |> TierHook.assign_tier(@wide)

      owned = [:capability_tier, :viewport_width_px, :__changed__]

      assert Map.drop(after_round_trip.assigns, owned) == Map.drop(before.assigns, owned),
             """
             Crossing the editing threshold and coming back changed an assign the
             tier does not own.

             before: #{inspect(Map.drop(before.assigns, owned))}
             after:  #{inspect(Map.drop(after_round_trip.assigns, owned))}

             FR-009 forbids losing in-progress work across a crossing, and the
             tier is a presentation filter over retained state -- never a reason
             to drop it.
             """

      # The guard: a comparison of two empty maps would pass.
      assert map_size(Map.drop(before.assigns, owned)) >= 3
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/tier-depends-current-width-not"
    property "the tier depends on the current width and not on how it got there",
             %{socket: socket} do
      # Rules out a tier that latches (`once :editing, always :editing`) or
      # accumulates. Both satisfy every boundary assertion a hand-written test
      # would make.
      check all(widths <- list_of(integer(320..2560), min_length: 1, max_length: 12)) do
        final = Enum.reduce(widths, socket, &TierHook.assign_tier(&2, &1))

        assert final.assigns.capability_tier == CapabilityTier.for_width(List.last(widths))
        assert final.assigns.viewport_width_px == List.last(widths)
      end
    end
  end

  describe "before the client has reported" do
    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/tier-defaults-viewing-which-available"
    test "the tier defaults to viewing, which is available at every width", %{socket: socket} do
      socket = TierHook.assign_tier(socket, nil)

      assert socket.assigns.capability_tier == :viewing
      assert socket.assigns.viewport_width_px == nil
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/later-nil-not-undo-width"
    test "a later nil does not undo a width that was reported", %{socket: socket} do
      socket =
        socket
        |> TierHook.assign_tier(@wide)
        |> TierHook.assign_tier(nil)

      assert socket.assigns.capability_tier == :editing
      assert socket.assigns.viewport_width_px == @wide
    end
  end

  describe "telemetry (Principle VII)" do
    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/first-width-socket-learns-not"
    test "the first width a socket learns is not a crossing", %{socket: socket} do
      # There was no earlier tier to cross from. Reporting one here would make
      # every session look like it crossed once before doing anything.
      TierHook.assign_tier(socket, @wide)

      refute_receive {:tier_telemetry, _, _, _}, 100
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/crossing-reports-direction"
    test "a crossing reports its direction", %{socket: socket} do
      socket = TierHook.assign_tier(socket, @wide)

      TierHook.assign_tier(socket, @narrow)

      assert_receive {:tier_telemetry, :changed, measurements, metadata}
      assert metadata.from == :editing
      assert metadata.to == :viewing
      assert metadata.width_px == @narrow
      assert measurements.count == 1
      assert measurements.width_px == @narrow
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/resize-within-tier-silent"
    test "a resize within a tier is silent", %{socket: socket} do
      socket = TierHook.assign_tier(socket, @wide)

      socket
      |> TierHook.assign_tier(@wide + 200)
      |> TierHook.assign_tier(@wide + 400)
      |> TierHook.assign_tier(CapabilityTier.editing_threshold_px())

      refute_receive {:tier_telemetry, _, _, _},
                     100,
                     """
                     A width change that did not change the tier was reported as a
                     crossing. Emitting per resize makes the crossing rate
                     uncountable -- and a resize is one drag's worth of events.
                     """
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/attribution-names-tenant-there"
    test "attribution names the tenant when there is one", %{socket: socket} do
      tenant_id = Ecto.UUID.generate()

      scope = %Lagrange.Scope{tenant: %Lagrange.Tenancy.Tenant{id: tenant_id}}

      socket
      |> assign(:scope, scope)
      |> TierHook.assign_tier(@wide)
      |> TierHook.assign_tier(@narrow)

      assert_receive {:tier_telemetry, :changed, _, metadata}

      # Asserting the id and not merely that the key is present: a key that is
      # always nil is indistinguishable from a key that is populated, until
      # someone tries to group by it.
      assert metadata.tenant_id == tenant_id
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/attribution-nil-rather-absent-there"
    test "attribution is nil rather than absent when there is no scope", %{socket: socket} do
      socket
      |> TierHook.assign_tier(@wide)
      |> TierHook.assign_tier(@narrow)

      assert_receive {:tier_telemetry, :changed, _, metadata}

      assert Map.has_key?(metadata, :tenant_id)
      assert Map.has_key?(metadata, :session_id)
      assert metadata.tenant_id == nil
    end
  end

  describe "the reported width is untrusted input" do
    # `for_width/1` is deliberately partial -- it takes a positive integer and
    # nothing else -- so everything a client can actually send has to be
    # coerced or refused at the boundary before it gets there.
    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/string-width-read"
    test "a string width is read", %{socket: socket} do
      assert TierHook.assign_tier(socket, "1440").assigns.capability_tier == :editing
    end

    @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/fractional-width-rounded-rather-crashing"
    test "a fractional width is rounded rather than crashing the LiveView", %{socket: socket} do
      socket = TierHook.assign_tier(socket, 1023.5)

      assert socket.assigns.viewport_width_px == 1024
      assert socket.assigns.capability_tier == :editing
    end

    for junk <- [0, -1, "", "wide", nil, %{}, [1024]] do
      @tag subject: "LagrangeWeb.Shell.Live.CapabilityTier/leaves-default-place/#{inspect(junk)}"
      test "#{inspect(junk)} leaves the default in place", %{socket: socket} do
        socket = TierHook.assign_tier(socket, unquote(Macro.escape(junk)))

        assert socket.assigns.capability_tier == :viewing
        assert socket.assigns.viewport_width_px == nil
      end
    end
  end
end
