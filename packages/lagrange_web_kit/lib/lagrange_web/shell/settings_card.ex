defmodule LagrangeWeb.Shell.SettingsCard do
  @moduledoc """
  Settings building blocks: section, card, row, and the "Not built" marker.
  Shared by `SettingsView` and `OrganizationSettingsView`.

  `settings_row/1` renders the marker from its `unbuilt` attribute, and
  `settings_card/1`'s `:row` requires `unbuilt`, so an unmarked row fails to
  compile. Do not add a way to suppress the marker.

  In partly-built sections callers pass
  `unbuilt={unbuilt_control?(row.control)}`, never a section-level boolean, so
  marker and control share one closed tag set.
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]

  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.Badge
  alias LagrangeWeb.Shell.UI.Button
  alias LagrangeWeb.Shell.UI.Card
  alias LagrangeWeb.Shell.UI.Separator
  alias LagrangeWeb.Shell.UI.Switch

  attr(:slug, :string, required: true, doc: "The section's `data-region` value.")
  attr(:title, :string, required: true)
  attr(:description, :string, default: nil, doc: "One line under the title.")

  attr(:statement, :string,
    default: nil,
    doc: "The one sentence the section opens with, under the heading."
  )

  attr(:mechanism, :string,
    default: nil,
    doc: ~S|`"none"` where the platform holds no mechanism for this subject.|
  )

  slot(:inner_block, required: true)

  @doc """
  One section, the only one in the document.

  `statement` is the section's opening sentence, owned by the caller;
  `mechanism="none"` boxes it and sets `data-mechanism="none"`. The statement
  does not replace per-row `unbuilt` markers.
  """
  def settings_section(assigns) do
    ~H"""
    <section
      data-part="settings-region"
      data-region={@slug}
      aria-labelledby={"settings-section-#{@slug}"}
      class="flex flex-col gap-ax-300"
    >
      <%!-- A `div` around the page's `<header>`: a block's own heading is the
            region's direct `header` child, the page's is not. --%>
      <div class="flex flex-col gap-ax-300">
        <header class="flex flex-col gap-ax-50">
          <h2 id={"settings-section-#{@slug}"} class={Type.at(:heading)}>{@title}</h2>
          <p :if={@description} class={"#{Type.at(:prose)} text-muted-foreground"}>
            {@description}
          </p>
        </header>
        <%!-- `data-mechanism` is absent when nil. --%>
        <p
          :if={@statement}
          data-part="region-statement"
          data-mechanism={@mechanism}
          class={[
            Type.at(:prose),
            "text-muted-foreground",
            @mechanism == "none" && "rounded-md border border-border bg-muted/40 p-ax-150"
          ]}
        >
          {@statement}
        </p>
      </div>
      {render_slot(@inner_block)}
    </section>
    """
  end

  attr(:title, :string, default: nil, doc: "The card's own heading, above it.")
  attr(:class, :any, default: nil)

  slot :row, doc: "One row. The slot's content is the control, aligned right." do
    attr(:label, :string, required: true)
    attr(:detail, :string)
    attr(:unbuilt, :boolean, required: true)

    attr(:hint, :string)
  end

  slot(:inner_block, doc: "Markup a row cannot express -- a form, an error, a list.")

  @doc """
  A card grouping related rows; the heading sits above it, not inside.

  Rows are slot entries so the card can place a `Separator` between them.
  """
  def settings_card(assigns) do
    ~H"""
    <header :if={@title} class="mt-ax-300 px-ax-400 first-of-type:mt-ax-100">
      <h3 class={Type.at(:title)}>{@title}</h3>
    </header>
    <%!-- `UI.Card`: `mix design.lint` refuses a hand-rolled card. --%>
    <Card.card
      data-part="settings-card"
      class={[!@title && "mt-ax-100", "px-ax-400 py-ax-350", @class]}
    >
      <div class="flex flex-col">
        <%= for {row, index} <- Enum.with_index(@row) do %>
          <Separator.separator :if={index > 0} class="bg-border-translucent" />
          <.settings_row
            label={row.label}
            detail={row[:detail]}
            unbuilt={row.unbuilt}
            hint={row[:hint]}
          >
            <:control>{render_slot(row)}</:control>
          </.settings_row>
        <% end %>
        <%!-- A rows-only caller still fills the slot with whitespace. --%>
        <Separator.separator :if={@row != []} class="bg-border-translucent last:hidden" />
        {render_slot(@inner_block)}
      </div>
    </Card.card>
    """
  end

  attr(:label, :string, required: true)
  attr(:detail, :string, default: nil, doc: "What the row's subject actually does.")
  attr(:unbuilt, :boolean, default: false, doc: "Whether this row's control does nothing.")

  attr(:hint, :string,
    default: nil,
    doc: "For an unbuilt row: what a developer needs to know to build it."
  )

  attr(:label_for, :string,
    default: nil,
    doc: "The id of the field this row's label names, where the control is one."
  )

  slot(:control, doc: "The control, aligned to the right. Empty for a stated-only row.")

  @doc """
  One row: subject left, control right. `unbuilt` renders only the marker; the
  caller disables the control. A form-field control passes `label_for` so the
  label becomes a real `<label>`.
  """
  def settings_row(assigns) do
    ~H"""
    <div
      data-part="settings-row"
      data-unbuilt={to_string(@unbuilt)}
      class="flex flex-wrap items-center justify-between gap-ax-700 py-ax-350 first:-mt-ax-350 last:-mb-ax-350 [&:has(+[role=separator]:last-child)]:-mb-ax-350"
    >
      <div class="flex min-w-0 flex-col gap-ax-50">
        <div class="flex flex-wrap items-center gap-ax-75">
          <label
            :if={@label_for}
            for={@label_for}
            data-part="settings-row-label"
            class={Type.at(:label)}
          >
            {@label}
          </label>
          <span :if={!@label_for} data-part="settings-row-label" class={Type.at(:label)}>
            {@label}
          </span>
          <.unbuilt_marker :if={@unbuilt} hint={@hint} />
        </div>
        <p
          :if={@detail}
          data-part="settings-row-detail"
          class={"#{Type.at(:prose)} text-muted-foreground"}
        >
          {@detail}
        </p>
      </div>

      <div :if={@control != []} class="flex max-w-full shrink-0 flex-wrap items-center gap-ax-100">
        {render_slot(@control)}
      </div>
    </div>
    """
  end

  attr(:hint, :string, default: nil)

  # Private so no marker renders apart from its row. The hint goes in `title`.
  defp unbuilt_marker(assigns) do
    ~H"""
    <Badge.badge
      variant="outline"
      data-part="unbuilt-marker"
      title={@hint}
      class={"#{Type.at(:detail)} border-dashed text-muted-foreground"}
    >
      {gettext("Not built")}
    </Badge.badge>
    """
  end

  @doc """
  A stable DOM id for the control on one row, from section and label (never
  an index). Two same-label rows in one section collide.
  """
  def control_id(section, label) do
    "settings-#{section}-" <>
      (label
       |> String.downcase()
       |> String.replace(~r/[^\p{L}\p{N}]+/u, "-")
       |> String.trim("-"))
  end

  attr(:control, :any, required: true, doc: "A tagged control. See `settings_control/1`.")
  attr(:id, :string, required: true)
  attr(:target, :any, default: nil, doc: "`phx-target` for a `:live_switch`'s press.")

  @doc """
  Renders every settings-row control from a tag:

  | Tag | Renders |
  |---|---|
  | `{:switch, checked?}` | a switch, disabled, in the given position |
  | `{:button, label}` | a button, disabled |
  | `{:choice, value}` | the current choice, as a button with a chevron |
  | `{:text, value}` | a value the surface only reports |
  | `{:live_switch, checked?, %{event: name, values: map}}` | a switch that works |

  Closed tag set: an unknown tag raises `FunctionClauseError`.

  `:live_switch` is the only working tag. `values` become `phx-value-*`, and
  `phx-value-enabled` sends the target state, not a flip. `phx-click` sits on
  the switch root so `Phoenix.LiveViewTest` can drive it.
  """
  def settings_control(%{control: {:switch, _checked}} = assigns) do
    assigns = assign(assigns, :checked, elem(assigns.control, 1))

    ~H"""
    <Switch.switch id={@id} checked={@checked} disabled />
    """
  end

  def settings_control(%{control: {:button, _label}} = assigns) do
    assigns = assign(assigns, :label, elem(assigns.control, 1))

    ~H"""
    <Button.button id={@id} type="button" variant="outline" size="sm" disabled>
      {@label}
    </Button.button>
    """
  end

  def settings_control(%{control: {:choice, _value}} = assigns) do
    assigns = assign(assigns, :value, elem(assigns.control, 1))

    ~H"""
    <Button.button id={@id} type="button" variant="outline" size="sm" disabled>
      {@value}
      <.icon name="lucide-chevron-right" class="size-4" />
    </Button.button>
    """
  end

  def settings_control(%{control: {:text, _value}} = assigns) do
    assigns = assign(assigns, :value, elem(assigns.control, 1))

    ~H"""
    <span id={@id} class={"#{Type.at(:body)} text-muted-foreground"}>{@value}</span>
    """
  end

  def settings_control(
        %{control: {:live_switch, _checked, %{event: _name, values: _values}}} = assigns
      ) do
    {:live_switch, checked, event} = assigns.control

    assigns =
      assigns
      |> assign(:checked, checked)
      |> assign(:event, !event[:press] && event.event)
      |> assign(:press, event[:press] || [])
      |> assign(
        :values,
        Map.new(event.values, fn {key, value} -> {"phx-value-#{key}", value} end)
      )

    ~H"""
    <Switch.switch
      id={@id}
      checked={@checked}
      phx-click={@event}
      phx-target={@target}
      phx-value-enabled={to_string(!@checked)}
      {@values}
      {@press}
    />
    """
  end

  @doc """
  Whether a row carrying this control tag is inoperable, and so carries the
  unbuilt marker. Closed over `settings_control/1`'s tag set.
  """
  def unbuilt_control?({:live_switch, _checked, _event}), do: false
  def unbuilt_control?({:switch, _checked}), do: true
  def unbuilt_control?({:button, _label}), do: true
  def unbuilt_control?({:choice, _value}), do: true
  def unbuilt_control?({:text, _value}), do: true

  @doc """
  A partly-built section's cards with every row's `:control` resolved by
  `control_fun`, which maps each catalogue row to its per-person tag. Resolve
  here, not in markup, so `statement_for/1` and the markers agree.
  """
  def resolve_controls(cards, control_fun) when is_function(control_fun, 1) do
    Enum.map(cards, fn card ->
      %{card | rows: Enum.map(card.rows, &Map.put(&1, :control, control_fun.(&1)))}
    end)
  end

  @doc """
  The `control_fun` both notification sections resolve with. A row naming a
  `:subject` is a live switch reading the stored preference; any other row
  keeps its catalogue tag. An absent preference is off; the LiveView decides
  `project_ref`.
  """
  @spec notification_control(map(), map()) :: tuple()
  def notification_control(%{subject: subject}, preferences) do
    {:live_switch, Map.get(preferences, subject, false),
     %{
       event: "toggle_notification",
       values: %{subject: subject},
       press:
         LiveOptimistic.flip("toggle_notification", "notification-#{subject}",
           state_key: "enabled"
         )
     }}
  end

  def notification_control(%{control: control}, _preferences), do: control

  @doc """
  The statement for cards whose rows carry resolved controls, split by
  `unbuilt_control?/1` as the marker is.
  """
  def statement_for(cards) do
    {unconnected, connected} =
      cards
      |> Enum.flat_map(& &1.rows)
      |> Enum.split_with(&unbuilt_control?(&1.control))

    partly_built_statement(
      Enum.map(connected, & &1.label),
      Enum.map(unconnected, & &1.label)
    )
  end

  @doc """
  The one statement a partly-built section opens with, computed from which of
  its rows work, naming both what is and is not connected.

  Both lists must be non-empty; otherwise `FunctionClauseError`.
  """
  # `ngettext`: "is" / "are" by how many subjects each list names.
  def partly_built_statement([_ | _] = connected, [_ | _] = unconnected) do
    ngettext(
      "%{subjects} is connected: what you choose there is stored against your own account, and %{product} acts on it.",
      "%{subjects} are connected: what you choose there is stored against your own account, and %{product} acts on it.",
      length(connected),
      subjects: subject_list(connected),
      product: Lagrange.Platform.Config.product_name()
    ) <>
      " " <>
      ngettext(
        "%{subjects} is not connected, and every control marked below is inoperable.",
        "%{subjects} are not connected, and every control marked below is inoperable.",
        length(unconnected),
        subjects: subject_list(unconnected)
      )
  end

  # "A", "A and B", "A, B and C" (no Oxford comma).
  defp subject_list([one]), do: one

  defp subject_list(labels) do
    {leading, [last]} = Enum.split(labels, -1)
    gettext("%{first} and %{last}", first: Enum.join(leading, ", "), last: last)
  end
end
