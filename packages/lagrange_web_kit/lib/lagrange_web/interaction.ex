defmodule LagrangeWeb.Interaction do
  use Boundary, deps: [], exports: :all

  @moduledoc """
  Every builder-initiated Studio interaction, and the responsiveness tier it is
  recorded at. The conformance suite reads the tiers; an interaction with no
  recorded tier fails.

  A compile-time list, not a runtime registry, so the full set is knowable
  without mounting anything. It records a claim; it does not route or
  intercept an interaction, and holds no durations.

  ## The tiers

  | Tier | What may be shown before the server answers |
  |---|---|
  | `:local` | everything — the interaction must not reach the server at all |
  | `:optimistic` | the change itself, reconciled against the answer |
  | `:acknowledged` | that the work was accepted and is running — never that it finished |
  | `:confirmed` | nothing of the result; showing it would be a lie |

  All four acknowledge input inside the same latency budget.

  ## Fields

  | Field | Contract |
  |---|---|
  | `key` | unique, stable across markup rewrites — not a DOM id, not a route |
  | `tier` | exactly one; no conditional tiers |
  | `reason` | why this tier and not the next stricter one; required for every tier |
  | `selector` | where the conformance suite presses, always on `/probe/interaction` |
  | `surface_selector` | where the control is on its own `surface`; defaults to `selector`, `:none` when the surface has no control |
  | `gesture` | `:press` (default) or `:hover` |
  | `surface` | the unit coverage is counted per |
  | `owner` | `:client` or `:server` — which side holds the value this changes |
  | `state` | the name of that value; two owners of one `state` is a build error |
  | `first_render` | what holds on the disconnected first render |
  | `address` | `:none`, `:replace` or `:push` — what it does to the address |
  | `effects` | a non-empty list forces `:confirmed` |
  """

  @tiers [:local, :optimistic, :acknowledged, :confirmed]

  # What holds before the socket connects: `:operable` for native elements and
  # listeners delegated at bundle load, `:inert` for anything a hook or a `JS`
  # command drives.
  # `:operable` is about response, not persistence: pre-connect state lives
  # only in the DOM and the connected render can reset it.
  @first_render_states [:operable, :inert]

  # What an interaction does to the address bar. `:local` entries must record
  # `:none`: an address change is a round trip.
  @address_effects [:none, :replace, :push]

  # Effects that force `tier: :confirmed` regardless of the author's
  # judgement. Data, so the check covers every entry the moment it is added.
  @forced_confirmed_effects [
    :destroys_data,
    :rebinds_organization,
    :changes_public_reachability,
    :crosses_revocation_boundary
  ]

  # Slowness is not a reason for a tier. A false positive is fixed by writing
  # a better reason.
  @slowness_vocabulary ~w(slow slower slowness expensive costly takes latency laggy)

  @interactions [
    # ---------------------------------------------------------------------
    # :local — the kit's interactive components, driven by the browser's own
    # element state. They must never reach the server.
    # ---------------------------------------------------------------------
    %{
      key: :collapsible_collapse,
      tier: :local,
      reason: "collapsing a region changes how much of it is shown, not what it says",
      selector: "#probe-collapsible [data-part='trigger']",
      surface: :interaction_probe,
      owner: :client,
      first_render: :operable,
      address: :none,
      state: :collapsible_open,
      effects: []
    },
    %{
      key: :dropdown_menu_open,
      tier: :local,
      reason:
        "opening a menu presents choices the document already carries; the choice itself is a separate interaction",
      selector: "#probe-dropdown [data-part='trigger']",
      surface: :interaction_probe,
      owner: :client,
      first_render: :operable,
      address: :none,
      state: :dropdown_open,
      effects: []
    },
    %{
      key: :popover_open,
      tier: :local,
      reason: "reveals content rendered with the page; no value is authored by opening it",
      selector: "#probe-popover [data-part='trigger']",
      surface: :interaction_probe,
      owner: :client,
      first_render: :operable,
      address: :none,
      state: :popover_open,
      effects: []
    },
    %{
      key: :tab_strip_select,
      tier: :local,
      reason:
        "chooses which of several already-rendered panels is shown; the panels do not differ by who is asking",
      selector: "#probe-tabs [data-part='trigger'][data-value='second']",
      surface: :interaction_probe,
      owner: :client,
      first_render: :operable,
      address: :none,
      state: :tabs_active_value,
      effects: []
    },
    # No tooltip entry: its authored 150 ms open delay exceeds the 100 ms
    # budget, and the registry cannot record an authored delay.

    # ---------------------------------------------------------------------
    # Probe stubs, so every tier has at least one interaction for the
    # cross-tier checks.
    # ---------------------------------------------------------------------
    %{
      key: :probe_address_discrete,
      tier: :optimistic,
      reason:
        "the panel it selects is already rendered, so showing the choice before the address settles misrepresents nothing",
      selector: "#probe-address-discrete",
      surface: :interaction_probe,
      owner: :server,
      first_render: :inert,
      address: :push,
      state: :probe_address_panel,
      effects: []
    },
    %{
      key: :probe_address_continuous,
      tier: :optimistic,
      reason:
        "a continuous gesture's intermediate positions are the builder's own input echoed back, not a claim about stored state",
      selector: "#probe-address-continuous",
      surface: :interaction_probe,
      owner: :server,
      first_render: :inert,
      address: :replace,
      state: :probe_address_position,
      effects: []
    },
    %{
      key: :probe_optimistic_edit,
      tier: :optimistic,
      reason:
        "reversing it restores exactly the prior value, and the prior value is not authored content",
      selector: "#probe-optimistic-trigger",
      surface: :interaction_probe,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :probe_optimistic_value,
      effects: []
    },
    %{
      key: :probe_acknowledged_run,
      tier: :acknowledged,
      reason:
        "the work continues after the reply, so showing it finished would be showing a result that does not exist yet",
      selector: "#probe-acknowledged-trigger",
      surface: :interaction_probe,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :probe_acknowledged_status,
      effects: []
    },
    # ---------------------------------------------------------------------
    # Studio's own interactions. `selector` is the stand-in on
    # `/probe/interaction`, which the conformance suite always visits;
    # `surface_selector` is the control on `/workspace/studio`. Each key needs
    # a matching `[data-probe='<key>']` section on the probe.
    %{
      key: :studio_rail_selection,
      tier: :optimistic,
      reason:
        "the panel it selects is already rendered by the platform's last confirmed state, so showing the choice before the address settles misrepresents nothing (018-FR-065)",
      selector: "#probe-studio-rail-trigger",
      surface: :studio,
      # Selecting a session in the `UI.SideNav` rail; the sweep presses the
      # first one rendered.
      surface_selector: "#studio-session-history [data-part='session-option']",
      owner: :server,
      first_render: :inert,
      address: :push,
      state: :studio_rail_selection_state,
      effects: []
    },
    %{
      key: :studio_project_or_conversation_creation,
      tier: :acknowledged,
      reason:
        "the record is not reachable, selectable, or addressable until the platform confirms it exists, so nothing is shown early to misrepresent -- only that the creation was received (018-FR-064)",
      selector: "#probe-studio-creation-trigger",
      surface: :studio,
      surface_selector: "#studio-create-conversation-submit",
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_creation_state,
      effects: []
    },
    %{
      key: :studio_conversation_rename,
      tier: :optimistic,
      reason:
        "reversing a rename loses no builder-authored information, so the displayed name may update before the platform confirms it (018-FR-060)",
      selector: "#probe-studio-rename-trigger",
      surface: :studio,
      # The key says project, but the control is the session rename. Renaming
      # the key means changing the probe's `data-probe` too.
      surface_selector: "#studio-rename-conversation-submit",
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_conversation_rename_state,
      effects: []
    },
    # ---------------------------------------------------------------------
    # The publish split button, as two entries: pressing publish reaches the
    # server, opening the target menu does not.
    # ---------------------------------------------------------------------
    %{
      key: :studio_publish,
      tier: :acknowledged,
      reason:
        "the deployment continues after the reply -- the product's `Studio.publish/3` answers with an enqueued job and the worker walks the phase chain afterwards -- so showing the publish finished would be showing a result that does not exist yet (studio/FR-058, FR-059/S4)",
      selector: "#probe-studio-publish-trigger",
      surface: :studio,
      surface_selector: "#studio-publish-button",
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_publish_state,
      effects: []
    },
    %{
      key: :studio_publish_target_menu,
      tier: :local,
      reason:
        "the menu presents targets the document already carries -- it was rendered from the same `PublishControl.read/1` the button was -- and whether it is open is state no server holds; choosing one of them is `:studio_publish`, a separate interaction (studio/FR-058/S3)",
      selector: "#probe-studio-publish-target [data-part='trigger']",
      surface: :studio,
      surface_selector: "#studio-publish-target-trigger",
      owner: :client,
      first_render: :operable,
      address: :none,
      state: :studio_publish_target_menu_open,
      effects: []
    },
    # ---------------------------------------------------------------------
    # The preview status check, not the poll's timer: the panel polls with no
    # control, so the probe section stands in as a pressable one.
    # ---------------------------------------------------------------------
    %{
      key: :studio_preview_status_check,
      tier: :confirmed,
      reason:
        "a displayed sandbox state is a claim that the platform has just observed the sandbox; showing one before the check comes back would tell the builder their application is running when nothing has looked, and there is no rollback for a reader who already believed it (019-FR-016, 019-FR-017)",
      selector: "#probe-studio-preview-trigger",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_preview_status_state,
      effects: []
    },
    # ---------------------------------------------------------------------
    # The canvas pan and zoom. `:optimistic`, not `:local`: the viewport lives
    # in the address and `StudioLive.handle_params/3` reads it back. The
    # display moves every frame; the address write is a trailing debounce, and
    # `:replace` keeps a gesture to one history entry. The probe stub pushes
    # on press, since the registry cannot record a delay.
    %{
      key: :studio_canvas_viewport,
      tier: :optimistic,
      reason:
        "a pan or zoom is presentation of where the builder already is; reversing a wrong value costs one more gesture, not a lost authored value (019-FR-021, 019/contracts/canvas-viewport.md)",
      selector: "#probe-studio-canvas-trigger",
      surface: :studio,
      # `:none`: a wheel turn or a drag has no control to press.
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :replace,
      state: :studio_canvas_viewport_state,
      effects: []
    },
    # ---------------------------------------------------------------------
    # Studio presses answered in the browser (studio/FR-332). The chosen
    # value lives in `.ClientState`'s store. Those driven by the hook or a
    # `JS` command are `:inert` until the socket mounts them; the kit's own
    # controls are `:operable`. `surface_selector: :none` marks a control the
    # sweep's chat arrangement does not render.
    # ---------------------------------------------------------------------
    %{
      key: :studio_transcript_call_fold,
      tier: :local,
      reason:
        "folding a tool call shows less of a transcript the page already holds; what was said does not change (studio/FR-332)",
      selector: "#probe-studio-call-fold-trigger",
      surface: :studio,
      surface_selector: :none,
      owner: :client,
      first_render: :operable,
      address: :none,
      state: :studio_transcript_call_folds,
      effects: []
    },
    %{
      key: :studio_composer_breadth_menu,
      tier: :local,
      reason:
        "the menu shows counts the composer already carries; choosing one is the form's own change (studio/FR-332)",
      selector: "#probe-studio-breadth [data-part='trigger']",
      surface: :studio,
      surface_selector: "[data-part='studio-breadth'] [data-part='trigger']",
      owner: :client,
      first_render: :operable,
      address: :none,
      state: :studio_composer_breadth_menu_open,
      effects: []
    },
    %{
      key: :studio_composer_method_menu,
      tier: :local,
      reason:
        "the menu shows methods the composer already carries; choosing one is the form's own change (studio/FR-332)",
      selector: "#probe-studio-method [data-part='trigger']",
      surface: :studio,
      surface_selector: "[data-part='studio-method'] [data-part='trigger']",
      owner: :client,
      first_render: :operable,
      address: :none,
      state: :studio_composer_method_menu_open,
      effects: []
    },
    %{
      key: :studio_code_directory_collapse,
      tier: :local,
      reason:
        "collapsing a directory hides entries already listed; expanding one is a separate, optimistic press (studio/FR-332)",
      selector: "#probe-studio-code-collapse",
      surface: :studio,
      surface_selector: :none,
      owner: :client,
      first_render: :inert,
      address: :none,
      state: :studio_code_directory_folds,
      effects: []
    },
    %{
      key: :studio_canvas_full_height,
      tier: :local,
      reason:
        "Fit or Full page changes how much of a rendered card is shown, not what it renders (studio/FR-332)",
      selector: "#probe-studio-full-height",
      surface: :studio,
      surface_selector: :none,
      owner: :client,
      first_render: :inert,
      address: :none,
      state: :studio_canvas_card_height,
      effects: []
    },
    %{
      key: :studio_element_box_overlay,
      tier: :local,
      reason:
        "the overlay outlines boxes the frame already laid out; nothing is authored by showing it (studio/FR-332)",
      selector: "#probe-studio-box-overlay",
      surface: :studio,
      surface_selector: :none,
      owner: :client,
      first_render: :inert,
      address: :none,
      state: :studio_element_box_overlay_on,
      effects: []
    },
    %{
      key: :studio_tailwind_row,
      tier: :local,
      reason:
        "opening a row shows classes the inspector already carries; its shared count is fetched apart from the press (studio/FR-332)",
      selector: "#probe-studio-tailwind-row",
      surface: :studio,
      surface_selector: :none,
      owner: :client,
      first_render: :inert,
      address: :none,
      state: :studio_tailwind_rows_open,
      effects: []
    },
    %{
      key: :studio_asset_details_close,
      tier: :local,
      reason:
        "closing the details hides a panel already drawn; no asset is changed by it (studio/FR-332)",
      selector: "#probe-studio-asset-details-close",
      surface: :studio,
      surface_selector: :none,
      owner: :client,
      first_render: :inert,
      address: :none,
      state: :studio_asset_details_shown,
      effects: []
    },
    %{
      key: :studio_asset_removal_cancel,
      tier: :local,
      reason:
        "cancelling the removal question leaves the asset as it was; nothing was sent to undo (studio/FR-332)",
      selector: "#probe-studio-asset-removal-cancel",
      surface: :studio,
      surface_selector: :none,
      owner: :client,
      first_render: :inert,
      address: :none,
      state: :studio_asset_removal_asked,
      effects: []
    },
    %{
      key: :studio_rail_pin,
      tier: :local,
      reason:
        "a pin orders this person's own rail and is kept in their browser; the projects and sessions are unchanged (studio/FR-332, studio/FR-333)",
      selector: "#probe-studio-rail-pin",
      surface: :studio,
      surface_selector: "[data-part='project-pin']",
      owner: :client,
      first_render: :inert,
      address: :none,
      state: :studio_rail_pins,
      effects: []
    },
    # ---------------------------------------------------------------------
    # Studio presses drawn at once and settled on the server's reply
    # (studio/FR-334). `LiveOptimistic` puts the shown state back when the
    # reply refuses or never comes.
    # ---------------------------------------------------------------------
    %{
      key: :studio_canvas_item_select,
      tier: :optimistic,
      reason:
        "selecting a card says which frame the inspector describes; putting it back restores a selection the platform already held, and nothing authored changes (studio/FR-334)",
      selector: "#probe-studio-card-b",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_canvas_inspected_item,
      effects: []
    },
    %{
      key: :studio_view_select,
      tier: :optimistic,
      reason:
        "every view is drawn from state the page already holds, so showing the chosen one before the address settles misrepresents nothing (studio/FR-334)",
      selector: "#probe-studio-view-code",
      surface: :studio,
      surface_selector: "[data-part='view-action'][data-value='code']",
      owner: :server,
      first_render: :inert,
      address: :push,
      state: :studio_view_shown,
      effects: []
    },
    %{
      key: :studio_code_directory_expand,
      tier: :optimistic,
      reason:
        "the directory opens at once and reads busy until its listing lands; a refused listing closes it again, and no file changes (studio/FR-334)",
      selector: "#probe-studio-code-directory-trigger",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_code_directory_listing,
      effects: []
    },
    %{
      key: :studio_settings_section_select,
      tier: :optimistic,
      reason:
        "a settings section is drawn from what the page holds; putting it back restores a view, not data",
      selector: "#probe-studio_settings_section_select-b",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :replace,
      state: :studio_settings_section,
      effects: []
    },
    %{
      key: :studio_design_variant_select,
      tier: :optimistic,
      reason:
        "choosing a variant says which design is shown; the press writes nothing a refusal would lose",
      selector: "#probe-studio_design_variant_select-b",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_design_variant,
      effects: []
    },
    %{
      key: :studio_code_tab_close,
      tier: :optimistic,
      reason: "a closed tab is a reading position; putting it back loses nothing",
      selector: "#probe-studio_code_tab_close-b",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_code_tabs,
      effects: []
    },
    %{
      key: :studio_notification_toggle,
      tier: :optimistic,
      reason:
        "a notification choice harms nothing while unsaved, and the switch returns if the write fails",
      selector: "#probe-studio_notification_toggle-b",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_notification_preference,
      effects: []
    },
    %{
      key: :studio_rail_archive,
      tier: :optimistic,
      reason:
        "archiving hides a row and destroys nothing; a refusal returns the row to its place",
      selector: "#probe-studio_rail_archive-b",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_rail_archived,
      effects: []
    },
    %{
      key: :studio_queued_brief_remove,
      tier: :optimistic,
      reason: "a queued brief has not started; one that has is refused and its row returns",
      selector: "#probe-studio_queued_brief_remove-b",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_queued_briefs,
      effects: []
    },
    %{
      key: :studio_canvas_page_remove,
      tier: :optimistic,
      reason: "a removed page is set aside and can be restored, so showing it gone is not a loss",
      selector: "#probe-studio_canvas_page_remove-b",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_canvas_set_aside,
      effects: []
    },
    %{
      key: :studio_attachment_remove,
      tier: :optimistic,
      reason: "an unsent attachment is the person's draft; a refusal draws the chip back",
      selector: "#probe-studio_attachment_remove-b",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_attachments,
      effects: []
    },
    %{
      key: :studio_send,
      tier: :optimistic,
      reason:
        "the message shows and the field empties at the press, and the words stay held until the answer returns or accepts them",
      selector: "#probe-studio_send-b",
      surface: :studio,
      surface_selector: :none,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :studio_composer_send,
      effects: []
    },
    %{
      key: :probe_confirmed_destroy,
      tier: :confirmed,
      reason:
        "it destroys a record, and a destruction shown before it happened cannot be taken back by rolling the display back",
      selector: "#probe-confirmed-trigger",
      surface: :interaction_probe,
      owner: :server,
      first_render: :inert,
      address: :none,
      state: :probe_confirmed_record,
      effects: [:destroys_data]
    }
  ]

  # =====================================================================
  # Compile-time validation: a malformed entry fails the build, before it can
  # shadow a real misclassification.
  # =====================================================================

  for %{key: key} = entry <- @interactions do
    missing =
      Enum.reject(
        [:key, :tier, :reason, :selector, :surface, :owner, :state, :first_render, :address],
        &Map.has_key?(entry, &1)
      )

    if missing != [] do
      raise CompileError,
        description:
          "LagrangeWeb.Interaction entry #{inspect(key)} is missing #{inspect(missing)}"
    end

    if entry.address not in @address_effects do
      raise CompileError,
        description:
          "LagrangeWeb.Interaction entry #{inspect(key)} records address " <>
            "#{inspect(entry.address)}; expected one of #{inspect(@address_effects)}"
    end

    if entry.first_render not in @first_render_states do
      raise CompileError,
        description:
          "LagrangeWeb.Interaction entry #{inspect(key)} records first_render " <>
            "#{inspect(entry.first_render)}; expected one of #{inspect(@first_render_states)}. " <>
            "FR-013a: what holds on the disconnected first render must be stated, not left open."
    end

    if Map.get(entry, :gesture, :press) not in [:press, :hover] do
      raise CompileError,
        description:
          "LagrangeWeb.Interaction entry #{inspect(key)} has gesture " <>
            "#{inspect(entry.gesture)}; expected :press or :hover"
    end

    if entry.tier not in @tiers do
      raise CompileError,
        description:
          "LagrangeWeb.Interaction entry #{inspect(key)} has tier #{inspect(entry.tier)}, " <>
            "which is not one of #{inspect(@tiers)}"
    end

    # Required for every tier, not only `:optimistic`.
    if !(is_binary(entry.reason) and String.trim(entry.reason) != "") do
      raise CompileError,
        description:
          "LagrangeWeb.Interaction entry #{inspect(key)} has no reason. Every tier needs one, " <>
            "including #{inspect(entry.tier)}: a defensively confirmed interaction with no " <>
            "recorded reason is indistinguishable from a reasoned one, and it just feels slow forever."
    end

    # Slowness is not a reason for a tier.
    cited =
      entry.reason
      |> String.downcase()
      |> String.split(~r/[^a-z]+/, trim: true)
      |> Enum.filter(&(&1 in @slowness_vocabulary))

    if cited != [] do
      raise CompileError,
        description: """
        LagrangeWeb.Interaction entry #{inspect(key)} gives slowness as its reason \
        for tier #{inspect(entry.tier)}, citing #{inspect(cited)}.

          #{entry.reason}

        FR-002: operation slowness is not a reason to assign a tier. Slowness is \
        a reason to make something faster. Say what showing the result early \
        would misrepresent, or what reversing it would lose.
        """
    end

    # An optional `surface_selector` must be a usable selector or `:none`. An
    # empty string would match every element, which reads as coverage.
    case Map.get(entry, :surface_selector, :absent) do
      :absent ->
        :ok

      :none ->
        :ok

      home when is_binary(home) ->
        if String.trim(home) == "" do
          raise CompileError,
            description:
              "LagrangeWeb.Interaction entry #{inspect(key)} has a blank surface_selector. " <>
                "Write the selector, or `:none` if the surface has no control for it."
        end

      other ->
        raise CompileError,
          description:
            "LagrangeWeb.Interaction entry #{inspect(key)} records surface_selector " <>
              "#{inspect(other)}; expected a selector string or `:none`."
    end

    unknown_effects =
      Enum.reject(Map.get(entry, :effects, []), &(&1 in @forced_confirmed_effects))

    if unknown_effects != [] do
      raise CompileError,
        description:
          "LagrangeWeb.Interaction entry #{inspect(key)} lists unknown effects " <>
            "#{inspect(unknown_effects)}; known effects are #{inspect(@forced_confirmed_effects)}"
    end
  end

  # Duplicate keys fail the build: a second entry would silently shadow the
  # first.
  duplicate_keys =
    @interactions
    |> Enum.frequencies_by(& &1.key)
    |> Enum.filter(fn {_key, count} -> count > 1 end)
    |> Enum.map(&elem(&1, 0))

  if duplicate_keys != [] do
    raise CompileError,
      description: "LagrangeWeb.Interaction has duplicate keys: #{inspect(duplicate_keys)}"
  end

  # One value, one owner. Two entries owning the same `state` from different
  # sides agree until they do not, and then a control snaps back for no
  # visible reason.
  contested_state =
    @interactions
    |> Enum.group_by(& &1.state)
    |> Enum.filter(fn {_state, entries} ->
      entries |> Enum.map(& &1.owner) |> Enum.uniq() |> length() > 1
    end)
    |> Enum.map(&elem(&1, 0))

  if contested_state != [] do
    raise CompileError,
      description:
        "LagrangeWeb.Interaction has state claimed by both client and server: " <>
          "#{inspect(contested_state)}. One value, one owner (FR-011a)."
  end

  @doc "Every recorded interaction."
  @spec all() :: [map()]
  def all, do: @interactions

  @doc "Every tier, in increasing strictness."
  @spec tiers() :: [atom()]
  def tiers, do: @tiers

  @doc """
  The entry for `key`.

  Raises rather than returning `nil`: an unrecorded key is an unclassified
  interaction, and the error names it.
  """
  @spec fetch!(atom()) :: map()
  def fetch!(key) do
    case Enum.find(@interactions, &(&1.key == key)) do
      nil ->
        raise ArgumentError,
              "no interaction recorded for #{inspect(key)}. Recorded keys: " <>
                inspect(Enum.map(@interactions, & &1.key))

      entry ->
        entry
    end
  end

  @doc "Every interaction on `surface`. Coverage is counted per surface."
  @spec by_surface(atom()) :: [map()]
  def by_surface(surface), do: Enum.filter(@interactions, &(&1.surface == surface))

  @doc """
  Where `entry`'s control is on its own surface, or `:none` if it has none.

  Defaults to `selector`. It differs only for an entry the conformance suite
  drives against a stand-in on `/probe/interaction`.
  """
  @spec surface_selector(map()) :: String.t() | :none
  def surface_selector(entry), do: Map.get(entry, :surface_selector, entry.selector)

  @doc "Every interaction recorded at `tier`."
  @spec by_tier(atom()) :: [map()]
  def by_tier(tier), do: Enum.filter(@interactions, &(&1.tier == tier))

  @doc "The address effects an entry may record."
  @spec address_effects() :: [atom()]
  def address_effects, do: @address_effects

  @doc "The first-render states an entry may record."
  @spec first_render_states() :: [atom()]
  def first_render_states, do: @first_render_states

  @doc "Every surface the registry names."
  @spec surfaces() :: [atom()]
  def surfaces, do: @interactions |> Enum.map(& &1.surface) |> Enum.uniq()

  @doc """
  The effects that force `tier: :confirmed`.
  """
  @spec forced_confirmed_effects() :: [atom()]
  def forced_confirmed_effects, do: @forced_confirmed_effects

  @doc """
  The gesture that reaches this control, defaulting to `:press`.

  Not cosmetic: the instrument stamps the first event (`pointerover` for a
  hover, `pointerdown` for a press), and arming on the wrong one stamps too
  early, silently eating into every budget.
  """
  @spec gesture(map()) :: :press | :hover
  def gesture(entry), do: Map.get(entry, :gesture, :press)

  @doc """
  Whether this entry is forced to `:confirmed` regardless of the author's
  judgement: it destroys data, rebinds the session's organization, changes what
  is publicly reachable, or crosses the revocation boundary.
  """
  @spec forced_confirmed?(map()) :: boolean()
  def forced_confirmed?(entry) do
    Enum.any?(Map.get(entry, :effects, []), &(&1 in @forced_confirmed_effects))
  end
end
