defmodule LagrangeWeb.Shell.Rail do
  @moduledoc """
  The organization's projects and, beneath each, its conversations
  (`contracts/rail-and-arrangement.md`).

  Contract:

    * Every project's sessions are rendered, from the product's project list
      with no extra read (Q10).
    * The collapse governs the `<aside>`, not the `<nav>`: the agent chat shares
      the column through the `:beneath` slot.
    * Everything inside the `<aside>` is the vendored UI kit's parts; the rail
      triggers execute `phx-toggle-sidebar`, which this module supplies.
    * Selection is a `phx-click`, never `<.link patch>` (`027`):
      the product's `Live.StudioLive` updates and `push_patch`es itself.
    * Collapse and panel choice are client-only:
      dispatched as `lagrange:client-state` at `#studio` and restored
      by `StudioLive`'s `.ClientState` hook. No assign, no event, no address.
      `data-state` on `#studio-sidebar` is `expanded`/`collapsed`;
      `data-expanded` on a project's list is `true`/`false`.
    * `conversation.status` is `nil` for a thread with no runs; render no chip.

  ⚠️ The `<aside>` is this module's own, not a page-level shadcn sidebar:
  that root is `hidden md:block` and `fixed`, which would drop the rail below
  768px and lift it over `#studio-header`.

  Activity order and labels live in
  `LagrangeWeb.Shell.Rail.Presenter`.
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.UI.Form
  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]
  import LagrangeWeb.Shell.UI.Input

  alias LagrangeWeb.Shell.Draft
  alias LagrangeWeb.Shell.Rail.Archive
  alias LagrangeWeb.Shell.Rail.Presenter
  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.ActionMenu
  alias LagrangeWeb.Shell.UI.Button
  alias LagrangeWeb.Shell.UI.Dialog
  alias LagrangeWeb.Shell.UI.DropdownMenu
  alias LagrangeWeb.Shell.UI.ScrollArea
  alias LagrangeWeb.Shell.UI.SideNav
  alias LagrangeWeb.Shell.UI.Toggle

  alias LagrangeWeb.Shell.Tiers
  alias Phoenix.LiveView.JS

  attr(:loading?, :boolean,
    default: false,
    doc: "the first response's frame, before the projects are read."
  )

  attr(:projects, :list, required: true, doc: "The org's projects, as the product lists them.")
  attr(:open_project_id, :string, default: nil)
  attr(:selected_conversation_id, :string, default: nil)

  attr(:create_conversation_form, :any,
    default: nil,
    doc: "`Lagrange.Engine.Thread` `:open` form (`studio-chat-first-surface` 2.3)."
  )

  attr(:create_conversation_error, :string, default: nil)

  attr(:home_path, :string, default: "/", doc: "Where the logo leads.")

  attr(:new_project_path, :string,
    default: "/workspace/studio",
    doc: "Where New project patches to."
  )

  attr(:logo, :map,
    default: %{
      mark: "/images/logo.svg",
      light: "/images/logo_on_light.svg",
      dark: "/images/logo_on_dark.svg"
    },
    doc: "The mark beside an open project, and the full logo on light and dark grounds."
  )

  attr(:rail_state, :string,
    values: ~w(expanded collapsed),
    default: "expanded",
    doc: """
    The collapse on FIRST render; the visitor surface and a workspace with
    no projects pass `"collapsed"`.

    ⚠️ A default, not a memory: after first render the client owns it
    (`studio-surface-system` 4.1, `.ClientState`).
    """
  )

  attr(:rename_conversation_form, :any,
    default: nil,
    doc: """
    The selected conversation's `:rename` form (`studio-chat-first-surface`
    2.3/4.2); `nil` with none selected, which hides rename.
    """
  )

  attr(:float?, :boolean,
    default: false,
    doc: "drawn over the arrangement at every tier, so a toggle never resizes it."
  )

  attr(:archived, :map, default: nil, doc: "the opened archive, or `nil`.")
  attr(:rail_delete, :map, default: nil, doc: "the item a delete asks about.")

  attr(:mark, :boolean,
    default: false,
    doc: "`studio/FR-1007`: draw the selected session as one mark moved on the client."
  )

  slot(:beneath, doc: "D96: the agent chat, beneath the project tree.")

  slot(:account, doc: "the account control, beside the logo in the heading.")

  def rail(assigns) do
    ~H"""
    <%!-- An overlay below `Tiers.min_width(:columns)`,
          a column at and above it.

          ⚠️ `data-rail` (overlay open, read below the tier), `data-state`
          (collapse, read at/above it) and `data-rail-tab` (`agent`/`sessions`) are three separate
          facts; never merge them.

          ⚠️ The `md:` half re-asserts `flex` for `expanded` only; a bare
          `md:flex` would defeat the collapse. `group` drives the panels
          below; `peer` drives the expand trigger. --%>
    <aside
      id="studio-sidebar"
      data-part="sidebar"
      data-state={@rail_state}
      data-client-state="rail.collapsed"
      data-client-attribute="data-state"
      data-rail="closed"
      data-rail-tab="agent"
      phx-toggle-sidebar={collapse_command()}
      data-float={@float? && "true"}
      class={sidebar_class(@float?)}
    >
      <%!-- the rail heading -- mark,
            open project, panel toggle, collapse.

            ⚠️ Rendered in every arrangement, including with no project open.
           --%>
      <header
        data-part="rail-heading"
        class="flex shrink-0 items-center gap-ax-100 py-ax-200 pe-ax-75 ps-ax-200"
      >
        <%!-- the logo, a link home. With no project open the full logo names the
              surface; with one open, the mark alone leaves the row to the
              project switcher. --%>
        <.link
          navigate={@home_path}
          data-part="studio-wordmark"
          aria-label={Lagrange.Platform.Config.product_name()}
          class={[
            "flex shrink-0 items-center rounded-md",
            if(@open_project_id, do: "size-5 justify-center", else: @account == [] && "me-auto")
          ]}
        >
          <img :if={@open_project_id} src={@logo.mark} alt="" class="size-5" />
          <img
            :if={is_nil(@open_project_id)}
            src={@logo.light}
            alt=""
            class="w-20 dark:hidden"
          />
          <img
            :if={is_nil(@open_project_id)}
            src={@logo.dark}
            alt=""
            class="hidden w-20 dark:block"
          />
        </.link>
        <div :if={@account != []} class={["flex shrink-0", !@open_project_id && "me-auto"]}>
          {render_slot(@account)}
        </div>

        <DropdownMenu.dropdown_menu
          :if={@open_project_id}
          id="studio-project-switcher"
          class="min-w-0 flex-1 basis-0"
        >
          <DropdownMenu.dropdown_menu_trigger
            for="studio-project-switcher-content"
            id="studio-project-switcher-trigger"
            aria-label={
              gettext("Projects: %{project}",
                project: Presenter.project_label(@projects, @open_project_id)
              )
            }
            class={heading_trigger_class()}
          >
            <span class="min-w-0 truncate">{Presenter.project_label(@projects, @open_project_id)}</span>
            <.icon name="lucide-chevron-down" class="size-3 shrink-0 opacity-60" />
          </DropdownMenu.dropdown_menu_trigger>

          <%!-- ⚠️ The `max-h` scroll area keeps the menu below its trigger:
                a menu taller than the viewport is flipped upward. Use `ScrollArea`, not `overflow-y-auto` (`design.lint`). --%>
          <DropdownMenu.dropdown_menu_content
            id="studio-project-switcher-content"
            align="start"
            class="w-64"
          >
            <DropdownMenu.dropdown_menu_label>{gettext("Projects")}</DropdownMenu.dropdown_menu_label>

            <ScrollArea.scroll_area class="max-h-[50vh]">
              <DropdownMenu.dropdown_menu_group id="studio-project-switcher-items">
                <DropdownMenu.dropdown_menu_item
                  :for={view <- @projects}
                  data-project-id={view.project.id}
                  data-current={to_string(view.project.id == @open_project_id)}
                  aria-current={view.project.id == @open_project_id && "true"}
                  id={"studio-project-switcher-item-#{view.project.id}"}
                  phx-value-project-id={view.project.id}
                  {LiveOptimistic.pick("select_project", "rail-project", view.project.id, current: true)}
                >
                  <.icon
                    name="lucide-check"
                    class={
                    "size-4 shrink-0 #{if view.project.id != @open_project_id, do: "invisible"}"
                  }
                  />
                  <span class="truncate">{view.project.name}</span>
                </DropdownMenu.dropdown_menu_item>

                <p
                  :if={@projects == []}
                  data-part="studio-project-switcher-empty"
                  class={"px-ax-100 py-ax-85 #{Type.at(:body)} text-muted-foreground"}
                >
                  {gettext("No projects yet.")}
                </p>
              </DropdownMenu.dropdown_menu_group>
            </ScrollArea.scroll_area>

            <DropdownMenu.dropdown_menu_separator />

            <DropdownMenu.dropdown_menu_item
              id="studio-project-switcher-new"
              on-select={JS.patch(@new_project_path)}
            >
              <.icon name="lucide-plus" class="size-4 shrink-0" />
              <span>{gettext("New project")}</span>
            </DropdownMenu.dropdown_menu_item>
          </DropdownMenu.dropdown_menu_content>
        </DropdownMenu.dropdown_menu>

        <%!-- one icon toggle between
              the agent and sessions panels, only with a project open.

              ⚠️ Client-only: `rail_tab_command/0` is a
              `JS.dispatch`, never `JS.push`/`JS.patch`.

              ⚠️ Glyphs and labels read the `<aside>`'s `data-rail-tab`, not the
              toggle's own state, or they desync after `.ClientState` restores. --%>
        <Toggle.toggle
          :if={@open_project_id}
          id="studio-rail-panel-toggle"
          data-part="rail-panel-toggle"
          aria-label={gettext("Switch between the agent and the sessions")}
          phx-click={rail_tab_command()}
          class={"ms-auto hidden w-control-85 shrink-0 p-0 #{Tiers.at(:columns, "inline-flex")}"}
        >
          <.icon
            name="lucide-clock"
            class="size-4 group-data-[rail-tab=sessions]:hidden"
          />
          <.icon
            name="lucide-messages-square"
            class="hidden size-4 group-data-[rail-tab=sessions]:inline-block"
          />
          <span class="sr-only group-data-[rail-tab=sessions]:hidden">{gettext("Sessions")}</span>
          <span class="sr-only hidden group-data-[rail-tab=sessions]:inline">{gettext("Agent")}</span>
        </Toggle.toggle>

        <%!-- last in the row. `ms-auto`
              is on the panel toggle so the pair sits together at the end. --%>
        <.rail_collapse_trigger />
        <Button.button
          :if={is_nil(@open_project_id)}
          id="studio-rail-overlay-close"
          type="button"
          variant="ghost"
          size="icon-sm"
          aria-controls="studio-sidebar"
          phx-click={show_layer("main")}
          data-part="rail-overlay-close"
          aria-label={gettext("Close")}
          class={["inline-flex", Tiers.at(:columns, "hidden")]}
        >
          <.icon name="lucide-x" class="size-4" />
        </Button.button>
      </header>

      <%!-- the session title/status row is removed; see `sessions_nav/1`. --%>

      <%!-- Sessions panel; the whole column on landing.

            ⚠️ Visibility reads the `<aside>`'s `data-rail-tab`; the rules apply
            only with a project open. --%>
      <div
        id={@open_project_id && "studio-rail-panel-sessions"}
        data-part="rail-sessions"
        aria-busy={@loading? && "true"}
        class={[
          "flex min-h-0 flex-1 flex-col",
          @open_project_id && "hidden group-data-[rail-tab=sessions]:flex"
        ]}
      >
        <%!-- new, rename,
              delete in one menu; typing happens in dialogs. Form
              ids, fields and events are unchanged.

              ⚠️ Gated on a project, not a session: `StudioLive` reads `@project`. --%>
        <div
          :if={@open_project_id}
          data-part="session-actions"
          class="flex shrink-0 items-center justify-end px-ax-100 py-ax-75"
        >
          <ActionMenu.action_menu
            id="studio-session-actions"
            label={gettext("Session actions")}
            size="sm"
          >
            <%!-- `FR-060`, `FR-061`: `title` is optional. --%>
            <ActionMenu.action_menu_item
              id="studio-new-session-trigger"
              data-part="new-session-trigger"
              commandfor="studio-new-session-content"
              command="show-modal"
            >
              {gettext("New session")}
            </ActionMenu.action_menu_item>

            <%!-- `FR-063`: only with a selected conversation. --%>
            <ActionMenu.action_menu_item
              :if={@rename_conversation_form}
              id="studio-rename-session-trigger"
              data-part="rename-session-trigger"
              commandfor="studio-rename-session-content"
              command="show-modal"
            >
              {gettext("Rename session")}
            </ActionMenu.action_menu_item>

            <ActionMenu.action_menu_separator :if={@selected_conversation_id} />

            <%!-- FR-022: cancels runs via the product's conversation delete.
                  FR-066's fallback selection is in `StudioLive`.
    --%>
            <ActionMenu.action_menu_item
              :if={@selected_conversation_id}
              variant="destructive"
              id={"studio-delete-conversation-#{@selected_conversation_id}"}
              data-part="delete-conversation"
              on-select={
                JS.push("delete_conversation",
                  value: %{"conversation-id" => @selected_conversation_id}
                )
              }
            >
              {gettext("Delete session")}
            </ActionMenu.action_menu_item>
          </ActionMenu.action_menu>
        </div>

        <ScrollArea.scroll_area class="min-h-0 flex-1">
          <.sessions_nav
            projects={@projects}
            open_project_id={@open_project_id}
            selected_conversation_id={@selected_conversation_id}
            mark={@mark}
          />
          <Archive.archived_entry :if={@projects != [] or @archived} archived={@archived} />
        </ScrollArea.scroll_area>

        <Archive.delete_dialog target={@rail_delete} />

        <%!-- ⚠️ Each dialog is a closed `<dialog>` until a menu item opens it;
              the forms stay in the DOM for `Phoenix.LiveViewTest`. --%>
        <Dialog.dialog :if={@open_project_id} id="studio-new-session">
          <Dialog.dialog_content
            id="studio-new-session-content"
            aria-labelledby="studio-new-session-title"
            class={Tiers.at(:columns, "max-w-md")}
          >
            <Dialog.dialog_header>
              <Dialog.dialog_title id="studio-new-session-title">
                {gettext("New session")}
              </Dialog.dialog_title>
            </Dialog.dialog_header>
            <.form
              for={@create_conversation_form}
              phx-submit="create_conversation"
              id="studio-create-conversation-form"
            >
              <.form_item class="min-w-0 space-y-ax-75">
                <.form_label
                  for="studio-create-conversation-title"
                  class={"#{Type.at(:body)} text-muted-foreground"}
                >
                  {gettext("Conversation title")}
                </.form_label>
                <.form_control>
                  <.input
                    field={@create_conversation_form[:title]}
                    id="studio-create-conversation-title"
                    {Presenter.new_session_draft(@projects, @open_project_id)}
                    type="text"
                    placeholder={gettext("New conversation")}
                    class={"h-auto w-full min-w-0 rounded-md border border-border px-ax-100 py-ax-75 #{Type.at(:body)}"}
                  />
                </.form_control>
                <Button.button
                  type="submit"
                  variant="outline"
                  size="sm"
                  phx-disable-with={gettext("Starting…")}
                  id="studio-create-conversation-submit"
                  class="w-full"
                >
                  {gettext("New")}
                </Button.button>
              </.form_item>
              <.form_message
                field={@create_conversation_form[:title]}
                role="alert"
                data-part="create-conversation-field-error"
                class="mt-ax-75"
              />
            </.form>
            <p
              :if={@create_conversation_error}
              role="alert"
              id="studio-create-conversation-error"
              data-part="create-conversation-error"
              class={"mt-ax-75 #{Type.at(:body)} text-on-destructive"}
            >
              {@create_conversation_error}
            </p>
          </Dialog.dialog_content>
        </Dialog.dialog>

        <Dialog.dialog :if={@rename_conversation_form} id="studio-rename-session">
          <Dialog.dialog_content
            id="studio-rename-session-content"
            aria-labelledby="studio-rename-session-title"
            class={Tiers.at(:columns, "max-w-md")}
          >
            <Dialog.dialog_header>
              <Dialog.dialog_title id="studio-rename-session-title">
                {gettext("Rename session")}
              </Dialog.dialog_title>
            </Dialog.dialog_header>
            <.form
              for={@rename_conversation_form}
              id="studio-rename-conversation-form"
              {LiveOptimistic.submit(
                "rename_conversation",
                "conversation-title-#{@selected_conversation_id}",
                "conversation[title]",
                exec: JS.dispatch("phx:lagrange:close-dialog", detail: %{id: "studio-rename-session-content"}),
                refused: JS.dispatch("lagrange:show-modal", to: "#studio-rename-session-content")
              )}
            >
              <.form_item class="min-w-0 space-y-ax-75">
                <.form_label
                  for="studio-conversation-title"
                  class={"#{Type.at(:body)} text-muted-foreground"}
                >
                  {gettext("Conversation title")}
                </.form_label>
                <.form_control>
                  <.input
                    field={@rename_conversation_form[:title]}
                    id="studio-conversation-title"
                    {Draft.over("conversation-title", @rename_conversation_form, :title)}
                    type="text"
                    placeholder={Presenter.untitled()}
                    class={"h-auto w-full min-w-0 rounded-md border border-border px-ax-100 py-ax-75 #{Type.at(:body)}"}
                  />
                </.form_control>
                <Button.button
                  type="submit"
                  variant="outline"
                  size="sm"
                  id="studio-rename-conversation-submit"
                  class="w-full"
                >
                  {gettext("Rename")}
                </Button.button>
              </.form_item>
              <.form_message
                field={@rename_conversation_form[:title]}
                role="alert"
                id="studio-rename-conversation-error"
                data-part="rename-conversation-error"
                class="mt-ax-75"
              />
            </.form>
          </Dialog.dialog_content>
        </Dialog.dialog>
      </div>

      <%!-- The agent panel.

            ⚠️ `flex-1` only with a project open; on landing it is `hidden`,
            or an empty `flex-1` sibling takes half the column. --%>
      <div
        id={@open_project_id && "studio-rail-panel-agent"}
        data-part="rail-beneath"
        class={[
          "flex min-h-0 flex-col",
          if(@open_project_id,
            do: "flex-1 group-data-[rail-tab=sessions]:hidden",
            else: "hidden"
          )
        ]}
      >
        <%!-- Below the column tier the chat is the phone's main layer; its
              bar opens the menu beneath it and the canvas over it. --%>
        <div
          :if={@open_project_id}
          data-part="chat-bar"
          class={[
            "flex shrink-0 items-center justify-between px-ax-150 pt-ax-100",
            Tiers.at(:columns, "hidden")
          ]}
        >
          <.rail_overlay_trigger />
          <Button.button
            id="studio-canvas-layer-trigger"
            type="button"
            variant="outline"
            size="icon-lg"
            phx-click={show_layer("canvas")}
            data-part="canvas-layer-trigger"
            aria-label={gettext("Show the canvas")}
          >
            <.icon name="lucide-panels-top-left" class="size-5" />
          </Button.button>
        </div>
        {render_slot(@beneath)}
      </div>
    </aside>
    """
  end

  attr(:projects, :list, required: true, doc: "As `rail/1`'s.")
  attr(:open_project_id, :string, default: nil)
  attr(:selected_conversation_id, :string, default: nil)
  attr(:mark, :boolean, default: false, doc: "As `rail/1`'s.")

  @doc """
  Every project with its sessions, as one navigation rendered in both
  arrangements.

  A project heading posts `select_project`; a session posts
  `select_conversation` with `conversation-id`, and choosing one in an unopened
  project opens it. Status is data
  (`data-conversation-status`), not paint.

  ⚠️ `data-part="session-group"` + `data-project-id` and
  `data-part="session-option"` + `data-conversation-id`,
  `data-conversation-status`, `data-current` are test selectors
  (`SelectorDisciplineTest`); do not rename.

  Two sections (`Presenter.split_tasks/2`): `data-part="session-tasks"` holds
  the open session and every live run across projects, each row with
  `data-project-id` and its `session-project` name, a live one with
  `session-running`; `data-part="session-history-group"` holds the project
  groups with their other sessions.

  ⚠️ Pass `data-part` as `SideNav`'s `part` attr, never via `:global`: a second
  `data-part` renders and the browser keeps the first.
  """
  @spec sessions_nav(map()) :: Phoenix.LiveView.Rendered.t()
  def sessions_nav(assigns) do
    {tasks, history} =
      Presenter.split_tasks(
        Presenter.ordered_projects(assigns.projects),
        assigns.selected_conversation_id
      )

    assigns = assign(assigns, tasks: tasks, history: history)

    ~H"""
    <%!-- Pins are `rail.pins` members in this browser (`.ClientState`), each
          row's `data-pinned`. A pinned row and the hairline after it take
          `order-first`; the hairline shows only between pinned and unpinned. --%>
    <SideNav.side_nav
      id="studio-session-history"
      label={gettext("Sessions")}
      part="session-history"
      mark={@mark}
      phx-hook={@mark && "LagrangeWeb.Shell.Rail.RailMark"}
      class={["h-full p-0 [&_li[data-pinned]]:order-first", @mark && "relative isolate"]}
    >
      <SideNav.side_nav_group
        :if={@tasks != []}
        id="studio-session-tasks"
        label={gettext("Tasks")}
        part="session-tasks"
        label_class={section_label()}
      >
        <.session_row
          :for={task <- @tasks}
          conversation={task.conversation}
          project={task.project}
          source={task.source}
          selected_conversation_id={@selected_conversation_id}
        />
      </SideNav.side_nav_group>

      <SideNav.side_nav_group
        :if={@history != []}
        id="studio-session-history-group"
        label={gettext("History")}
        part="session-history-group"
        label_class={section_label()}
      >
        <%!-- Rows are `w-full`, sessions indented `ps-ax-500` under the project
              heading. ⚠️ Use `pe-`/`py-` with `ps-`, not `px-` plus a `ps-`
              override (source order would decide). --%>
        <.project_group
          :for={view <- @history}
          view={view}
          open_project_id={@open_project_id}
          selected_conversation_id={@selected_conversation_id}
        />
        <li
          role="presentation"
          data-part="project-pinned-divider"
          class={["mx-ax-100 h-px bg-border", pinned_divider()]}
        />
      </SideNav.side_nav_group>

      <:empty :if={@history == []}>
        <p
          data-part="session-history-empty"
          class={["px-ax-100", Type.at(:body), "text-muted-foreground"]}
        >
          {gettext("No projects yet.")}
        </p>
      </:empty>
    </SideNav.side_nav>
    <script :if={@mark} :type={Phoenix.LiveView.ColocatedHook} name=".RailMark">
      export default {
        mounted() {
          this.mark = this.el.querySelector("[data-part='side-nav-mark']")
          this.at = null
          this.place = () => {
            const row = this.el.querySelector("[data-part='session-option'][aria-current]")
            const box = row?.getBoundingClientRect()
            if (!row) {
              delete this.el.dataset.markReady
              this.at = null
              return
            }
            if (!box.height) {
              this.hidden = true
              return
            }
            const frame = this.el.getBoundingClientRect()
            const next = { row, x: box.left - frame.left, y: box.top - frame.top, w: box.width, h: box.height }
            const last = this.at
            if (last && last.row === next.row && last.x === next.x && last.y === next.y && last.w === next.w && last.h === next.h) {
              this.el.dataset.markReady = ""
              return
            }
            const travel = !this.hidden && last !== null && last.row !== next.row
            this.hidden = false
            if (!travel) { this.mark.style.transition = "none" }
            this.mark.style.width = `${next.w}px`
            this.mark.style.height = `${next.h}px`
            this.mark.style.transform = `translate(${next.x}px, ${next.y}px)`
            if (!travel) {
              void this.mark.offsetWidth
              this.mark.style.transition = ""
            }
            this.at = next
            this.el.dataset.markReady = ""
          }
          this.changed = new MutationObserver(this.place)
          this.changed.observe(this.el, {
            attributes: true,
            childList: true,
            subtree: true,
            attributeFilter: ["aria-current", "data-pinned"]
          })
          this.sized = new ResizeObserver(this.place)
          this.sized.observe(this.el)
          this.place()
        },
        updated() { this.place() },
        destroyed() {
          this.changed.disconnect()
          this.sized.disconnect()
        }
      }
    </script>
    """
  end

  attr(:view, :map, required: true)
  attr(:open_project_id, :string, default: nil)
  attr(:selected_conversation_id, :string, default: nil)

  defp project_group(assigns) do
    ~H"""
    <SideNav.side_nav_group
      id={"studio-session-group-#{@view.project.id}"}
      label={@view.project.name}
      current?={@view.project.id == @open_project_id}
      part="session-group"
      data-project-id={@view.project.id}
      {Archive.removes("project", @view.project.id)}
      label_class={"#{Type.at(:label)} text-foreground"}
      data-client-state="rail.pins"
      data-client-member={@view.project.id}
      data-client-attribute="data-pinned"
    >
      <:heading>
        <span class="group/side-nav-heading relative flex min-w-0">
          <button
            type="button"
            id={"studio-session-group-trigger-#{@view.project.id}"}
            phx-value-project-id={@view.project.id}
            {LiveOptimistic.pick("select_project", "rail-project", @view.project.id, current: true)}
            data-part="session-group-trigger"
            data-project-id={@view.project.id}
            aria-current={@view.project.id == @open_project_id && "true"}
            class={[
              "flex w-full min-w-0 items-center gap-ax-100 rounded-md px-ax-100 py-ax-75 text-left",
              "ax-transition ax-wash-hover hover:text-accent-foreground ax-focus"
            ]}
          >
            <.icon name="lucide-folder" class="size-4 shrink-0" />
            <span class="min-w-0 flex-1 truncate pe-ax-400 group-hover/side-nav-heading:pe-ax-700">
              {@view.project.name}
            </span>
          </button>
          <span class="absolute inset-y-0 end-ax-50 flex items-center">
            <Archive.row_menu
              kind="project"
              id={@view.project.id}
              label={@view.project.name}
              reveal="group-hover/side-nav-heading:opacity-100 group-hover/side-nav-heading:pointer-events-auto"
            />
            <.pin_toggle
              kind="project"
              id={@view.project.id}
              label={@view.project.name}
              reveal="group-hover/side-nav-heading:opacity-100 group-hover/side-nav-heading:pointer-events-auto"
            />
          </span>
        </span>
      </:heading>

      <%!-- Selecting a session also switches to the agent panel
            (`show_agent_panel/1`, piped after the push). --%>
      <.session_row
        :for={conversation <- @view.history}
        conversation={conversation}
        source={Presenter.fork_source(conversation, @view.conversations)}
        selected_conversation_id={@selected_conversation_id}
      />
      <li
        :if={@view.history != []}
        role="presentation"
        data-part="session-pinned-divider"
        class={["my-ax-50 ms-ax-500 me-ax-100 h-px bg-border", pinned_divider()]}
      />

      <:empty :if={@view.conversations == []}>
        <p class={["py-ax-75 pe-ax-100 ps-ax-500", Type.at(:body), "text-muted-foreground"]}>
          {gettext("No sessions yet.")}
        </p>
      </:empty>
    </SideNav.side_nav_group>
    """
  end

  attr(:conversation, :map, required: true)
  attr(:source, :map, default: nil, doc: "The conversation this one was forked from, or `nil`.")
  attr(:project, :map, default: nil, doc: "Its project, named under a task; `nil` in history.")
  attr(:selected_conversation_id, :string, default: nil)

  defp session_row(assigns) do
    row = removable_row(assigns.conversation.thread.id)

    row =
      if assigns.project, do: Map.put(row, "data-project-id", assigns.project.id), else: row

    assigns = assign(assigns, row: row, live?: Presenter.live?(assigns.conversation))

    ~H"""
    <SideNav.side_nav_item
      current?={@conversation.thread.id == @selected_conversation_id}
      id={"studio-session-option-#{@conversation.thread.id}"}
      phx-value-conversation-id={@conversation.thread.id}
      {LiveOptimistic.pick("select_conversation", "rail-conversation", @conversation.thread.id,
        current: true,
        exec: show_agent_panel(%JS{})
      )}
      part="session-option"
      data-conversation-id={@conversation.thread.id}
      data-conversation-status={@conversation.status}
      data-forked-from={@source && @source.id}
      row={@row}
      class={[
        "w-full py-ax-100 pe-ax-100",
        if(@project, do: "ps-ax-100", else: "ps-ax-500"),
        Type.at(:body),
        "text-muted-foreground"
      ]}
    >
      <span
        id={"studio-session-title-#{@conversation.thread.id}"}
        class="block truncate pe-ax-400 group-hover/side-nav-item:pe-ax-700"
        {LiveOptimistic.shows("conversation-title-#{@conversation.thread.id}", text: true)}
      >{Presenter.session_label(@conversation)}</span>
      <span
        :if={@source}
        data-part="session-fork-of"
        class={"block truncate pe-ax-400 #{Type.at(:annotation)}"}
      >
        {gettext("Fork of %{title}", title: @source.title)}
      </span>
      <span
        :if={@project}
        data-part="session-project"
        class={"block truncate pe-ax-400 #{Type.at(:annotation)}"}
      >
        {@project.name}
      </span>
      <:trailing :if={@live?}>
        <span
          data-part="session-running"
          class={[
            "size-2 rounded-full bg-notice",
            @conversation.status == :in_progress && "animate-pulse motion-reduce:animate-none"
          ]}
          aria-hidden="true"
        />
        <span class="sr-only">{live_label(@conversation.status)}</span>
      </:trailing>
      <:action>
        <Archive.row_menu
          kind="conversation"
          id={@conversation.thread.id}
          label={Presenter.session_label(@conversation)}
          reveal="group-hover/side-nav-item:opacity-100 group-hover/side-nav-item:pointer-events-auto"
        />
        <.pin_toggle
          kind="session"
          id={@conversation.thread.id}
          label={Presenter.session_label(@conversation)}
          reveal="group-hover/side-nav-item:opacity-100 group-hover/side-nav-item:pointer-events-auto"
        />
      </:action>
    </SideNav.side_nav_item>
    """
  end

  defp section_label, do: [Type.at(:annotation), "text-muted-foreground"]

  defp live_label(:in_progress), do: gettext("Running")
  defp live_label(:queued), do: gettext("Queued")
  defp live_label(_awaiting_decision), do: gettext("Awaiting a decision")

  defp pin_state(id),
    do: %{
      "data-client-state" => "rail.pins",
      "data-client-member" => id,
      "data-client-attribute" => "data-pinned"
    }

  defp pinned_divider,
    do: [
      "order-first hidden",
      "[&:is([data-pinned]~*):is([data-client-member]:not([data-pinned])~*)]:block"
    ]

  attr(:kind, :string, required: true, values: ~w(project session))
  attr(:id, :string, required: true)
  attr(:label, :string, required: true)
  attr(:reveal, :string, required: true, doc: "The group-hover class that shows it at rest.")

  # The pin: hidden and inert at rest with a pointer, shown on hover, focus, when pinned, or on touch.
  defp pin_toggle(assigns) do
    ~H"""
    <button
      type="button"
      data-part={"#{@kind}-pin"}
      data-client-toggle="rail.pins"
      data-client-state="rail.pins"
      data-client-member={@id}
      data-client-attribute="aria-pressed"
      aria-pressed="false"
      aria-label={gettext("Pin %{name}", name: @label)}
      class={[
        "group/pin ax-transition ax-focus inline-flex size-6 items-center justify-center rounded-sm",
        "text-muted-foreground opacity-0 pointer-events-none ax-wash-hover hover:text-foreground",
        "focus-visible:opacity-100 aria-pressed:opacity-100 aria-pressed:pointer-events-auto",
        "[@media(hover:none)]:opacity-100 [@media(hover:none)]:pointer-events-auto",
        @reveal
      ]}
    >
      <%!-- ⚠️ `aria-label`, not `sr-only` text: inside the group heading a
            span's words would be read into the list label. --%>
      <.icon name="lucide-pin" class="size-3.5 group-aria-pressed/pin:hidden" />
      <.icon
        name="lucide-pin-filled"
        class="hidden size-3.5 group-aria-pressed/pin:inline-block"
      />
    </button>
    """
  end

  # floating, the rail keeps the overlay at every tier and
  # slides out, so the arrangement under it is never resized.
  defp sidebar_class(true) do
    [
      "group peer ax-rail-float absolute inset-y-0 left-0 z-30 flex min-h-0 shrink-0 flex-col",
      "border-r border-border bg-card shadow-floating",
      "data-[rail=closed]:invisible data-[state=collapsed]:hidden data-[state=collapsed]:opacity-0",
      Tiers.at(:columns, [
        "data-[rail=closed]:visible",
        "data-[state=expanded]:flex",
        "data-[state=collapsed]:flex",
        "data-[state=collapsed]:-translate-x-full"
      ])
    ]
  end

  defp sidebar_class(false) do
    [
      # ⚠️ `ax-rail-reveal`, not `ax-transition`: only a discrete-`display`
      # transition keeps the fade visible both ways while the region leaves
      # the layout. See `app.css`.
      "group peer ax-rail-reveal absolute inset-y-0 left-0 z-30 flex min-h-0 w-64 shrink-0 flex-col",
      "border-r border-border bg-card shadow-floating",
      "data-[rail=closed]:invisible data-[state=collapsed]:hidden data-[state=collapsed]:opacity-0",
      Tiers.at(:columns, [
        "data-[rail=closed]:visible",
        "static",
        "z-auto",
        # On the pasteboard at the tier; below it an overlay, so it keeps
        # the card ground, border and shadow.
        "shadow-none",
        "bg-transparent",
        "border-0",
        "data-[state=expanded]:flex",
        # Collapsed, it stays laid out and eases its width shut.
        "data-[state=collapsed]:flex",
        # `studio-ui-polish` 5.3, `studio/FR-038/S2`/`S4`: `--ax-rail-w`,
        # clamped in `app.css`; below the tier the overlay is `w-64`.
        "ax-rail-width"
      ])
    ]
  end

  # Heading triggers read as text, ghost-style (a dropdown trigger is not a
  # `Button.button`). `h-control-85`/`px-ax-100`: the hover ground is the only
  # box, so a smaller inset would sit on the glyphs.
  defp heading_trigger_class do
    [
      "flex h-control-85 w-full min-w-0 items-center gap-ax-50 rounded-md px-ax-100",
      Type.at(:body),
      "ax-transition ax-wash-hover hover:text-accent-foreground ax-focus"
    ]
  end

  # handled by `.ClientState` in the product's `Live.StudioLive`. Values are the
  # `<aside>`'s `data-state` vocabulary, `expanded`/`collapsed`.
  defp collapse_command do
    JS.dispatch("lagrange:client-state",
      to: "#studio",
      detail: %{
        target: "studio-sidebar",
        attribute: "data-state",
        values: ["expanded", "collapsed"]
      }
    )
  end

  # As `collapse_command/0`. ⚠️ `agent` first: it is the rendered
  # default and the hook cycles from the current value.
  defp rail_tab_command do
    JS.dispatch("lagrange:client-state",
      to: "#studio",
      detail: %{
        target: "studio-sidebar",
        attribute: "data-rail-tab",
        values: ["agent", "sessions"]
      }
    )
  end

  defp removable_row(conversation_id) do
    conversation_id
    |> pin_state()
    |> Map.put("id", "studio-session-row-#{conversation_id}")
    |> Map.merge(Map.new(Archive.removes("conversation", conversation_id)))
  end

  # Shows the chat panel outright.
  # ⚠️ One value makes the hook's `(indexOf + 1) % length` cycle idempotent, and
  # the hook replays it after patch/rejoin; do not set the attribute directly.
  defp show_agent_panel(js) do
    JS.dispatch(js, "lagrange:client-state",
      to: "#studio",
      detail: %{
        target: "studio-sidebar",
        attribute: "data-rail-tab",
        values: ["agent"]
      }
    )
  end

  @doc """
  Collapses and restores the rail column. Present only at and above
  `Tiers.min_width(:columns)`; below it `rail_overlay_trigger/1` applies.
  """
  attr(:class, :any, default: nil, doc: "Placement, from the row that holds it.")
  attr(:rest, :global)

  def rail_collapse_trigger(assigns) do
    ~H"""
    <%!-- `ghost` + `icon-sm`, no border or padding. --%>
    <Button.button
      id="studio-rail-collapse-trigger"
      type="button"
      variant="ghost"
      size="icon-sm"
      aria-controls="studio-sidebar"
      phx-click={JS.exec("phx-toggle-sidebar", to: "#studio-sidebar")}
      data-part="rail-collapse"
      aria-label={gettext("Toggle sidebar")}
      class={["group hidden", Tiers.at(:columns, "inline-flex"), @class]}
      {@rest}
    >
      <span aria-hidden="true" class="flex text-muted-foreground group-hover:text-foreground">
        <span class="ax-sidebar-glyph"></span>
      </span>
    </Button.button>
    """
  end

  @doc """
  The way back from a collapsed column, laid out
  only while collapsed.

  ⚠️ Must be a direct sibling of the `<aside>`: `peer-data-[state=…]` is a
  sibling combinator.
  """
  attr(:rest, :global)

  def rail_expand_trigger(assigns) do
    ~H"""
    <Button.button
      id="studio-rail-expand-trigger"
      type="button"
      variant="ghost"
      size="icon-sm"
      aria-controls="studio-sidebar"
      phx-click={JS.exec("phx-toggle-sidebar", to: "#studio-sidebar")}
      data-part="rail-expand"
      aria-label={gettext("Show sidebar")}
      class={
        [
          "group hidden",
          # Absolute at the column tier: it sits over the strip the collapsed
          # column leaves, so its appearing moves nothing in the row.
          Tiers.at(:columns, ["absolute", "top-0", "left-0", "z-30"]),
          Tiers.at(:columns, "peer-data-[state=collapsed]:inline-flex")
        ]
      }
      {@rest}
    >
      <span aria-hidden="true" class="flex text-muted-foreground group-hover:text-foreground">
        <span class="ax-sidebar-glyph"></span>
      </span>
    </Button.button>
    """
  end

  @doc """
  Opens and closes the menu layer below `Tiers.min_width(:columns)`
  (`js/app/layers.js`). Rendered by the shell, since the menu beneath
  cannot hold its own opener.
  """
  attr(:rest, :global)

  def rail_overlay_trigger(assigns) do
    ~H"""
    <Button.button
      id="studio-rail-overlay-trigger"
      type="button"
      variant="outline"
      size="icon-lg"
      aria-controls="studio-sidebar"
      phx-click={JS.dispatch("lagrange:layer", detail: %{layer: "menu", toggle: true})}
      data-part="rail-overlay-trigger"
      aria-label={gettext("Menu")}
      class={["shrink-0", Tiers.at(:columns, "hidden")]}
      {@rest}
    >
      <%!-- Icon-only; `aria-label` names it. --%>
      <.icon name="lucide-menu" class="size-5" />
    </Button.button>
    """
  end

  defp show_layer(layer), do: JS.dispatch("lagrange:layer", detail: %{layer: layer})
end
