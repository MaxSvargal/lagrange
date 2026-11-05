defmodule LagrangeWeb.Shell.SettingsLayout do
  @moduledoc """
  The scaffold both settings surfaces render through: a
  section list in two named groups beside one open section, and the one place
  a section's title is written.

  The project's (`SettingsView`) and the organization's
  (`OrganizationSettingsView`) catalogues stay apart; only the layout and the
  titles are shared.

  ⚠️ Ids and `data-part`s are what the settings suites address. The group ids
  are `<part>-built` and `<part>-unbuilt`, so `part` names both the landmark
  and its groups.

  An entry posts `select_settings_section` rather than patching, since a
  `<.link patch>` locks the control until `handle_params/3` returns (see
  `SideNav`). Each surface's LiveView turns the event into the address.

  Below the column tier the list and the open section are two pages: an entry
  pushes the section in, its back button returns to the list. `data-pane` on
  the landmark holds which one shows, set on the client.
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]

  alias LagrangeWeb.Shell.Tiers
  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.ScrollArea
  alias LagrangeWeb.Shell.UI.SideNav
  alias Phoenix.LiveView.JS

  attr(:label, :string, required: true, doc: "The landmark's name, e.g. \"Project settings\".")
  attr(:nav_label, :string, required: true, doc: "The section list's name.")
  attr(:part, :string, required: true, doc: "The landmark's `data-part`; prefixes the group ids.")
  attr(:built_label, :string, required: true, doc: "The built group's heading.")
  attr(:built, :list, required: true, doc: "Built section slugs, in reading order.")
  attr(:unbuilt, :list, required: true, doc: "Slugs with no mechanism.")
  attr(:open, :string, required: true, doc: "The open section's slug.")

  slot(:header, doc: "What sits above the section list.")
  slot(:pane, required: true, doc: "The open section.")

  @doc """
  The section list beside the open section.

  ⚠️ Two named groups, not a flat list, so unbuilt subjects never sit at the
  same weight as built ones.
  """
  def settings_layout(assigns) do
    ~H"""
    <section
      data-part={@part}
      data-pane="list"
      aria-label={@label}
      class="ax-settings flex min-h-0 flex-1 flex-col md:flex-row"
    >
      <div
        data-part="settings-list"
        class="flex w-full shrink-0 flex-col gap-ax-200 py-ax-300 pr-ax-100 pl-ax-300 md:w-58"
      >
        {render_slot(@header)}

        <SideNav.side_nav label={@nav_label} part="settings-sections" class="pr-ax-100">
          <.section_group
            part={@part}
            id={"#{@part}-built"}
            label={@built_label}
            slugs={@built}
            open={@open}
          />
          <.section_group
            :if={@unbuilt != []}
            part={@part}
            id={"#{@part}-unbuilt"}
            label={gettext("Not built yet")}
            slugs={@unbuilt}
            open={@open}
          />
        </SideNav.side_nav>
      </div>

      <%!-- `ScrollArea`, not `overflow-auto`. --%>
      <ScrollArea.scroll_area
        id={"#{@part}-pane"}
        data-part="settings-pane"
        class="min-h-0 min-w-0 flex-1 md:ml-ax-100"
        {LiveOptimistic.shows("settings-section")}
      >
        <div class="mx-auto flex w-full max-w-4xl flex-col gap-ax-500 p-ax-300 md:p-ax-500">
          <button
            type="button"
            data-part="settings-back"
            phx-click={JS.set_attribute({"data-pane", "list"}, to: {:closest, "[data-pane]"})}
            class={[
              "ax-row ax-transition ax-focus -mb-ax-300 -ml-ax-100 flex min-h-11 items-center gap-ax-50 self-start px-ax-100 text-foreground-secondary",
              Type.at(:body),
              Tiers.at(:columns, "hidden")
            ]}
          >
            <.icon name="lucide-chevron-left" class="size-5" />
            {gettext("Settings")}
          </button>
          {render_slot(@pane)}
        </div>
      </ScrollArea.scroll_area>
    </section>
    """
  end

  attr(:part, :string, required: true)
  attr(:id, :string, required: true)
  attr(:label, :string, required: true)
  attr(:slugs, :list, required: true)
  attr(:open, :string, required: true)

  defp section_group(assigns) do
    ~H"""
    <SideNav.side_nav_group id={@id} label={@label}>
      <SideNav.side_nav_item
        :for={slug <- @slugs}
        current?={@open == slug}
        icon={section_icon(slug)}
        data-section={slug}
        id={"#{@id}-#{slug}"}
        phx-value-section={slug}
        {LiveOptimistic.pick("select_settings_section", "settings-section", slug,
          current: true,
          exec: JS.set_attribute({"data-pane", "open"}, to: {:closest, "[data-pane]"})
        )}
      >
        {section_title(slug)}
        <:trailing>
          <.icon
            name="lucide-chevron-right"
            class={["size-4 text-foreground-tertiary", Tiers.at(:columns, "hidden")]}
          />
        </:trailing>
      </SideNav.side_nav_item>
    </SideNav.side_nav_group>
    """
  end

  defp section_icon("general"), do: "lucide-sliders-horizontal"
  defp section_icon("environments"), do: "lucide-server"
  defp section_icon("domains"), do: "lucide-globe"
  defp section_icon("notifications"), do: "lucide-bell"
  defp section_icon("seo"), do: "lucide-search"
  defp section_icon("connected"), do: "lucide-plug"
  defp section_icon("application-secrets"), do: "lucide-key-round"
  defp section_icon("network"), do: "lucide-network"
  defp section_icon("integrations"), do: "lucide-blocks"
  defp section_icon("schedules"), do: "lucide-calendar-clock"
  defp section_icon("name"), do: "lucide-pencil"
  defp section_icon("members"), do: "lucide-users"
  defp section_icon("model-access"), do: "lucide-bot"
  defp section_icon("api-tokens"), do: "lucide-key-round"
  defp section_icon("usage"), do: "lucide-chart-column"
  defp section_icon("activity"), do: "lucide-activity"
  defp section_icon("organization-notifications"), do: "lucide-bell"
  defp section_icon("domain-joining"), do: "lucide-at-sign"
  defp section_icon("guidance"), do: "lucide-signpost"
  defp section_icon("billing"), do: "lucide-credit-card"

  @doc """
  A section's title, as the list and the section's heading print it. Every
  slug of both surfaces, each through `gettext`.
  """
  @spec section_title(String.t()) :: String.t()
  # The project's.
  def section_title("general"), do: gettext("General")
  def section_title("environments"), do: gettext("Environments")
  def section_title("domains"), do: gettext("Domains")
  def section_title("notifications"), do: gettext("Notifications")
  def section_title("seo"), do: gettext("Search engine metadata")
  def section_title("connected"), do: gettext("Connected")
  def section_title("application-secrets"), do: gettext("Application secrets")
  def section_title("network"), do: gettext("Network access")
  def section_title("integrations"), do: gettext("Integrations")
  def section_title("schedules"), do: gettext("Schedules")
  # The organization's.
  def section_title("name"), do: gettext("Name")
  def section_title("members"), do: gettext("Members")
  def section_title("model-access"), do: gettext("Model access")
  def section_title("api-tokens"), do: gettext("API tokens")
  def section_title("usage"), do: gettext("Usage")
  def section_title("activity"), do: gettext("Activity")
  def section_title("organization-notifications"), do: gettext("Notifications")
  def section_title("domain-joining"), do: gettext("Joining by email domain")
  def section_title("guidance"), do: gettext("Guidance")
  def section_title("billing"), do: gettext("Billing and plan")
end
