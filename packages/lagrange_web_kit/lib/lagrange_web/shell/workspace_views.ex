defmodule LagrangeWeb.Shell.WorkspaceViews do
  @moduledoc """
  The project heading: which of the workspace's views is shown.

  ## In the shell header

  At 375 px the `flex-nowrap` header has no room to spare, so the row holds
  only the rail controls, the project switcher, these actions and the account.

  ⚠️ Rendered by the shell but filled only in the project arrangement: the
  landing screen and the refusal page leave the `:views` slot empty.

  ## A group of actions, not a tab set

  A tab set owns its panels, but these panels are the server's: only the
  selected view is in the document, so a tablist's unselected triggers would
  point `aria-controls` at missing ids. `UI.ActionGroup` states what is really
  here, one named toolbar with the current action selected. Arrow-key
  movement is given up; each action is its own tab stop.

  The live panel is labelled by `studio-views-trigger-<view>`, an id set on the
  server so the label resolves before any JavaScript runs.

  ## Why the selection is read and never held

  The view comes from the address and choosing one is a patch. `@view` is
  re-read on every render, so no client-side selection can be reverted by
  the navigation that changed it.
  """
  @moduledoc tier: :extension
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]

  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.ActionButton
  alias LagrangeWeb.Shell.UI.ActionGroup

  attr :view, :atom, required: true, doc: "The view on screen, from the address."

  attr :views, :list,
    required: true,
    doc: "Every view as `{value, label, icon}`, in the order the heading lays them out."

  @doc """
  The view actions, for the top of the project arrangement.
  """
  def workspace_views(assigns) do
    ~H"""
    <%!-- ⚠️ A segmented control where only the selection carries a name: the
          current view is an accent pill with glyph and word, the rest bare
          glyphs (still named by `aria-label`) with hairlines between.

          ⚠️ Accent is right here despite `UI.ActionButton`'s "neutral": this
          is the view switcher, and the header has no primary action for it
          to outrank.

          ⚠️ The hairlines are `view-divider` elements, not `ActionGroup`'s
          `separated`, which would square the members' corners. --%>
    <%!-- The GROUP declares the gesture, not the
      member: the pressed member is the one that is NOT selected, and the box
      that moves is the selected one. A declaration on the member would put the
      scope on the wrong side of the animation. --%>
    <div
      id="studio-views"
      data-part="studio-views"
      data-view-transition
      class="flex shrink-0 items-center"
    >
      <%!-- ⚠️ One background, moved by the browser: the selected member
            carries `view-transition-name` (`assets/css/app.css`), so old and
            new selection are one box that the View Transitions API slides.

            ⚠️ This relies on `app.js` wrapping LiveView's patch in
            `document.startViewTransition`, armed on a press of these actions.

            ⚠️ No fallback: without support the selection moves without
            animating, which beats maintaining a measured polyfill. --%>
      <ActionGroup.action_group
        label={gettext("Workspace views")}
        shape="pill"
        flush
        class="ax-track-flat"
      >
        <%= for {row, index} <- Enum.with_index(@views) do %>
          <span
            :if={index > 0}
            role={!beside_selected?(@views, index, @view) && "separator"}
            aria-hidden={beside_selected?(@views, index, @view) && "true"}
            data-part="view-divider"
            class={[
              "h-ax-200 w-px shrink-0 bg-border-translucent",
              beside_selected?(@views, index, @view) && "opacity-0"
            ]}
          />
          <.view_action row={row} view={@view} />
        <% end %>
      </ActionGroup.action_group>
    </div>
    """
  end

  # The rule between two members hides beside the selected one, where it would
  # cut into the pill.
  defp beside_selected?(views, index, view) do
    selected = Enum.find_index(views, fn {value, _, _} -> value == to_string(view) end)
    index in [selected, selected && selected + 1]
  end

  attr :row, :any, required: true
  attr :view, :atom, required: true

  defp view_action(assigns) do
    {value, label, icon} = assigns.row

    assigns =
      assign(assigns,
        value: value,
        label: label,
        icon: icon,
        selected?: to_string(assigns.view) == value
      )

    ~H"""
    <%!-- ⚠️ The word shows on the selected member at every width; one label
          fits at 375px where four do not. --%>
    <%!-- ⚠️ `pl-`/`pr-` sort after the base `px-ax-100` and win it; a
            second `px-` only wins when its name sorts later, as `150` does. --%>
    <ActionButton.action_button
      id={"studio-views-trigger-#{@value}"}
      data-part="view-action"
      data-value={@value}
      data-view-transition-name={@selected? && "studio-view-tab"}
      size="md"
      shape="pill"
      selected={@selected?}
      aria-label={@label}
      phx-hook="LagrangeWeb.Shell.Layout.Optimistic"
      data-optimistic-group="studio.view"
      data-optimistic-event="select_view"
      data-optimistic-value={@value}
      data-optimistic-attribute="aria-pressed"
      data-optimistic-payload={Jason.encode!(%{"value" => @value})}
      class={[
        "gap-ax-75",
        Type.at(:body),
        if(@selected?, do: "px-ax-150", else: "pr-ax-100 pl-ax-150")
      ]}
    >
      <.icon name={@icon} class="size-4 shrink-0" />
      <%!-- The word rides the view transition's cross-fade; an entrance
            animation of its own would be a second, mistimed fade. --%>
      <span :if={@selected?}>{@label}</span>
    </ActionButton.action_button>
    """
  end
end
