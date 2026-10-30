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
    <%!-- A segmented control where only the selection carries a name: the
          current view is a pill with glyph and word, the rest bare glyphs
          (named by `aria-label`) with hairlines between. One thumb slides to
          the pressed member on the client; the press never waits for the
          server (`studio/FR-597`). --%>
    <div
      id="studio-views"
      data-part="studio-views"
      phx-hook=".ViewThumb"
      class="flex shrink-0 items-center"
    >
      <ActionGroup.action_group
        label={gettext("Workspace views")}
        shape="pill"
        flush
        class="ax-track-flat relative isolate"
      >
        <span data-part="view-thumb" aria-hidden="true" phx-update="ignore" id="studio-views-thumb" />
        <%= for {row, index} <- Enum.with_index(@views) do %>
          <span
            :if={index > 0}
            aria-hidden="true"
            data-part="view-divider"
            class="h-ax-200 w-px shrink-0 bg-border-translucent"
          />
          <.view_action row={row} view={@view} />
        <% end %>
      </ActionGroup.action_group>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".ViewThumb">
        export default {
          mounted() {
            this.thumb = this.el.querySelector("[data-part='view-thumb']")
            this.place = () => {
              const on = this.el.querySelector("[data-part='view-action'][aria-pressed='true']")
              if (!on) { return }
              this.thumb.style.width = `${on.offsetWidth}px`
              this.thumb.style.transform = `translateX(${on.offsetLeft}px)`
              this.el.dataset.thumbReady = ""
            }
            this.onPress = (event) => {
              const member = event.target.closest?.("[data-part='view-action']")
              if (member?.getAttribute("aria-pressed") === "true" && !member.hasAttribute("aria-busy")) {
                event.stopImmediatePropagation()
              }
            }
            this.el.addEventListener("click", this.onPress, true)
            this.pressed = new MutationObserver(this.place)
            this.pressed.observe(this.el, { attributes: true, subtree: true, attributeFilter: ["aria-pressed"] })
            this.sized = new ResizeObserver(this.place)
            this.el.querySelectorAll("[data-part='view-action']").forEach((member) => this.sized.observe(member))
            this.place()
          },
          updated() { this.place() },
          destroyed() {
            this.el.removeEventListener("click", this.onPress, true)
            this.pressed.disconnect()
            this.sized.disconnect()
          }
        }
      </script>
    </div>
    """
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
    <%!-- Every member carries its word; CSS shows it on the pressed one only,
          so a press re-lays out before the server answers. --%>
    <ActionButton.action_button
      id={"studio-views-trigger-#{@value}"}
      data-part="view-action"
      data-value={@value}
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
      class={["gap-ax-75 pr-ax-100 pl-ax-150", Type.at(:body)]}
    >
      <.icon name={@icon} class="size-4 shrink-0" />
      <span data-part="view-label">{@label}</span>
    </ActionButton.action_button>
    """
  end
end
