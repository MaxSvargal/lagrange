defmodule LagrangeWeb.Shell.CapabilityTier do
  @moduledoc """
  Which capabilities the current viewport admits (FR-008a,
  FR-008b, FR-009, SC-015, SC-016; data-model.md § Capability Tier).

  Below 1024 px (down to 375 px) Studio is a **viewing** surface: navigation,
  projects, conversations, run progress, previews and the element inspector
  (FR-060…FR-067). At or above it adds **editing**: canvas
  panning and zooming (FR-040).

  Contract:

  - `for_width/1` depends on the width alone -- no stored tier, no path
    dependence (property-tested over width sequences in
    `CapabilityTierStateTest`). `LagrangeWeb.Shell.Live.CapabilityTier.assign_tier/2`
    touches only its two assigns, so a crossing keeps all other state (SC-016).
  - `LagrangeWeb.Shell.Live.CapabilityTier` holds the tier on the socket (`:viewing`
    before the first report) and emits telemetry; `viewport_reporter/1` pushes
    resizes.
  - FR-009: the statement is generated from `capabilities/0`, the same list the
    gate reads, so nothing is gated unstated. `StudioLive`'s `set_editable/3`
    gates the inspector, and
    Studio renders `tier_statement/1` in the inspection panel where the editor
    would be.

  ⚠️ SC-016 does not yet cover composer text and attachments (`004` Phase B).

  ⚠️ The inspector gate is silent alone; without `tier_statement/1` it becomes
  the "omitting its control" FR-009 forbids.

  ⚠️ Disabled-with-reason rendering is unexercised: FR-040 canvas has no gated
  control yet (recorded in `tasks.md`).
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  alias LagrangeWeb.Shell.UI.Alert

  @editing_threshold_px 1024

  # FR-008a: viewing tier; FR-008b: editing tier. Both listed so the totality
  # test sees every capability placed.
  @capabilities [
    %{id: :navigation, tier: :viewing, label: gettext_noop("Navigation"), requirement: "FR-008a"},
    %{id: :projects, tier: :viewing, label: gettext_noop("Projects"), requirement: "FR-008a"},
    %{
      id: :conversations,
      tier: :viewing,
      label: gettext_noop("Conversations"),
      requirement: "FR-008a"
    },
    %{
      id: :run_progress,
      tier: :viewing,
      label: gettext_noop("Run progress and status"),
      requirement: "FR-008a"
    },
    %{
      id: :previews,
      tier: :viewing,
      label: gettext_noop("Page previews"),
      requirement: "FR-008a"
    },
    %{
      id: :canvas,
      tier: :editing,
      label: gettext_noop("Canvas panning and zooming"),
      requirement: "FR-040"
    },
    %{
      id: :inspector,
      tier: :viewing,
      label: gettext_noop("The element inspector"),
      requirement: "FR-060…FR-067"
    }
  ]

  @type tier :: :viewing | :editing

  @doc """
  Minimum CSS width for the editing tier (FR-008b). Callers use this, never a
  literal `1024`.
  """
  @spec editing_threshold_px() :: pos_integer()
  def editing_threshold_px, do: @editing_threshold_px

  @doc "Every capability the tier system governs, with the tier that admits it."
  @spec capabilities() :: [map()]
  def capabilities, do: @capabilities

  @doc """
  The tier a viewport of `width_px` admits (FR-008b). Total over positive
  integers; depends on nothing else.
  """
  @spec for_width(pos_integer()) :: tier()
  def for_width(width_px) when is_integer(width_px) and width_px >= @editing_threshold_px,
    do: :editing

  def for_width(width_px) when is_integer(width_px) and width_px > 0, do: :viewing

  @doc """
  Whether `capability` is offered at `tier`. Raises on an unknown id, so a typo
  neither gates nothing nor states a nonexistent capability.
  """
  @spec available?(atom(), tier()) :: boolean()
  def available?(capability, tier) when tier in [:viewing, :editing] do
    case Enum.find(@capabilities, &(&1.id == capability)) do
      nil ->
        raise ArgumentError,
              "unknown capability #{inspect(capability)}; known: " <>
                inspect(Enum.map(@capabilities, & &1.id))

      %{tier: :viewing} ->
        true

      %{tier: :editing} ->
        tier == :editing
    end
  end

  @doc """
  The capabilities `tier` does not admit, in declaration order (FR-009); the
  statement's source.
  """
  @spec unavailable(tier()) :: [map()]
  def unavailable(tier) when tier in [:viewing, :editing] do
    Enum.reject(@capabilities, &available?(&1.id, tier))
  end

  @doc """
  Every telemetry event emitted, for `010-observability` and the tests.
  """
  @spec events() :: [[atom()]]
  def events do
    [
      [:lagrange, :web, :capability_tier, :established],
      [:lagrange, :web, :capability_tier, :changed]
    ]
  end

  @doc """
  The metrics of `events/0`, which `Lagrange.Observability.Telemetry` adds once
  this module is in `config :lagrange_observability, :telemetry_modules`
  (`platform/FR-094`).
  """
  @spec metrics() :: [Telemetry.Metrics.t()]
  def metrics do
    [established, changed] = events()

    [
      Telemetry.Metrics.counter("lagrange.web.capability_tier.established.count",
        event_name: established,
        tags: [:tier],
        description: "Sessions by the capability tier their viewport admitted at mount"
      ),
      Telemetry.Metrics.counter("lagrange.web.capability_tier.changed.count",
        event_name: changed,
        tags: [:from, :to],
        description: "Crossings of the editing threshold, by direction"
      ),
      Telemetry.Metrics.summary("lagrange.web.capability_tier.established.width_px",
        event_name: established,
        description: "Reported viewport width at mount, in CSS pixels"
      )
    ]
  end

  @doc """
  Reporter plus statement in one place (FR-009). The container always renders:
  it carries the hook and a stable live region.

      <.capability_tier tier={@capability_tier} width_px={@viewport_width_px} />

  ⚠️ Studio uses the two parts separately; see `viewport_reporter/1`.
  """
  attr(:tier, :atom, required: true, values: [:viewing, :editing])
  attr(:width_px, :integer, default: nil)
  attr(:id, :string, default: "capability-tier")
  attr(:class, :string, default: nil)

  def capability_tier(assigns) do
    ~H"""
    <.viewport_reporter tier={@tier} id={@id} class={@class}>
      <.tier_statement tier={@tier} width_px={@width_px} />
    </.viewport_reporter>
    """
  end

  @doc """
  The element that reports the viewport width, and nothing else. Studio mounts
  it at the surface root for the whole session and puts `tier_statement/1` in
  the inspection panel.

      <.viewport_reporter tier={@capability_tier} id="studio-capability-tier" />

  ⚠️ Sole source of `"capability-tier:viewport"`: a width-gated page without it
  keeps its connect-time tier forever.

  ⚠️ One per page (each pushes every resize); never beside `capability_tier/1`.
  """
  attr(:tier, :atom, required: true, values: [:viewing, :editing])
  attr(:id, :string, default: "capability-tier")
  attr(:class, :string, default: nil)
  slot(:inner_block)

  def viewport_reporter(assigns) do
    ~H"""
    <div
      id={@id}
      phx-hook=".ViewportReporter"
      data-tier={@tier}
      data-inspector={@tier && to_string(available?(:inspector, @tier))}
      class={@class}
    >
      {render_slot(@inner_block)}
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".ViewportReporter">
      import hook from "@/js/studio/capability_tier/viewport_reporter.js";
      export default hook;
    </script>
    """
  end

  @doc """
  What the current tier does not admit, stated (FR-009). No hook, so it can
  render apart from `viewport_reporter/1`.

      <.tier_statement tier={@capability_tier} width_px={@viewport_width_px} />
  """
  attr(:tier, :atom, required: true, values: [:viewing, :editing])
  attr(:width_px, :integer, default: nil)

  attr(:class, :string,
    default: nil,
    doc: """
    Classes for the box, not the always-rendered (and at editing, empty) live
    region.
    """
  )

  def tier_statement(assigns) do
    assigns =
      assigns
      |> assign(:unavailable, unavailable(assigns.tier))
      |> assign(:threshold_px, @editing_threshold_px)

    ~H"""
    <%!-- An always-present polite live region; it speaks on the crossing.
            ⚠️ `<.alert>` defaults to `role="alert"`; `role="presentation"`
            lets only this region announce, once. --%>
    <div role="status" data-part="tier-statement">
      <Alert.alert
        :if={@unavailable != []}
        role="presentation"
        class={"bg-muted p-ax-300 text-muted-foreground #{@class}"}
      >
        <Alert.alert_title class="mb-ax-75 text-foreground">
          {gettext("Some capabilities need a wider window")}
        </Alert.alert_title>
        <Alert.alert_description data-part="tier-reason">
          {statement(@width_px, @threshold_px)}
        </Alert.alert_description>
        <ul class="mt-ax-100 list-disc pl-ax-350">
          <li :for={capability <- @unavailable} data-capability={capability.id}>
            {Gettext.gettext(LagrangeWeb.Gettext, capability.label)}
          </li>
        </ul>
      </Alert.alert>
    </div>
    """
  end

  # Capabilities render as a list, not joined prose, which reads badly as it grows.
  defp statement(nil, threshold_px) do
    gettext("These need a window at least %{threshold} pixels wide:", threshold: threshold_px)
  end

  defp statement(width_px, threshold_px) do
    gettext("This window is %{width} pixels wide. These need at least %{threshold} pixels:",
      width: width_px,
      threshold: threshold_px
    )
  end
end
