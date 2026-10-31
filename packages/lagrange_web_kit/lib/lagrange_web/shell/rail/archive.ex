defmodule LagrangeWeb.Shell.Rail.Archive do
  @moduledoc """
  The rail's archive and delete (`studio/FR-590`..`FR-592`): the row menu
  beside a pin, the confirmation a delete asks, and the one Archived entry at
  the bottom of the rail, read only when opened.

  Presses: `archive_rail_item`, `restore_rail_item`, `ask_rail_delete`,
  `delete_rail_item`, `cancel_rail_delete` (each with `kind`, `project` or
  `conversation`, and `id`) and `toggle_archived`.
  """
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]

  alias LagrangeWeb.Shell.Rail.Presenter
  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.ActionMenu
  alias LagrangeWeb.Shell.UI.Button
  alias LagrangeWeb.Shell.UI.Dialog
  alias LagrangeWeb.Shell.UI.Separator
  alias Phoenix.LiveView.JS

  attr :kind, :string, required: true, values: ~w(project conversation)
  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :reveal, :string, required: true, doc: "The group-hover class that shows it at rest."

  @doc "Archive and Delete for one row, beside its pin."
  def row_menu(assigns) do
    ~H"""
    <ActionMenu.action_menu
      id={"studio-rail-#{@kind}-actions-#{@id}"}
      label={gettext("Actions for %{name}", name: @label)}
      size="sm"
      data-rail-actions={@kind}
      class={[
        "ax-transition opacity-0 pointer-events-none focus-within:opacity-100 focus-within:pointer-events-auto",
        "has-[:popover-open]:opacity-100 has-[:popover-open]:pointer-events-auto",
        "[@media(hover:none)]:opacity-100 [@media(hover:none)]:pointer-events-auto",
        @reveal
      ]}
    >
      <ActionMenu.action_menu_item
        data-part="archive-item"
        id={"studio-rail-archive-#{@id}"}
        phx-value-kind={@kind}
        phx-value-id={@id}
        {LiveOptimistic.remove("archive_rail_item", item_group(@id), attribute: "data-pressed")}
      >
        <.icon name="lucide-archive" class="size-4 shrink-0" />
        {gettext("Archive")}
      </ActionMenu.action_menu_item>
      <ActionMenu.action_menu_item
        variant="destructive"
        data-part="delete-item"
        on-select={JS.push("ask_rail_delete", value: %{kind: @kind, id: @id})}
      >
        <.icon name="lucide-trash" class="size-4 shrink-0" />
        {gettext("Delete")}
      </ActionMenu.action_menu_item>
    </ActionMenu.action_menu>
    """
  end

  attr :target, :map, default: nil, doc: "`%{kind, id, name}` of the item a delete asks about."

  @doc "The confirmation a delete asks, offering Archive instead."
  def delete_dialog(assigns) do
    ~H"""
    <Dialog.dialog :if={@target} id="studio-rail-delete">
      <Dialog.dialog_content
        id={"studio-rail-delete-#{@target.id}"}
        open
        aria-labelledby="studio-rail-delete-title"
        aria-describedby="studio-rail-delete-description"
        on-close="cancel_rail_delete"
        class="max-w-md"
      >
        <Dialog.dialog_header>
          <Dialog.dialog_title id="studio-rail-delete-title">
            {delete_title(@target)}
          </Dialog.dialog_title>
          <Dialog.dialog_description id="studio-rail-delete-description">
            {delete_description(@target.kind)}
          </Dialog.dialog_description>
        </Dialog.dialog_header>
        <Dialog.dialog_footer class="gap-ax-75">
          <Button.button
            :if={!@target[:archived?]}
            type="button"
            variant="outline"
            id="studio-rail-delete-archive"
            phx-value-kind={@target.kind}
            phx-value-id={@target.id}
            {LiveOptimistic.remove("archive_rail_item", item_group(@target.id),
              attribute: "data-pressed"
            )}
          >
            {gettext("Archive instead")}
          </Button.button>
          <Button.button
            type="button"
            variant="destructive"
            id="studio-rail-delete-confirm"
            phx-click={JS.push("delete_rail_item", value: %{kind: @target.kind, id: @target.id})}
          >
            {gettext("Delete")}
          </Button.button>
        </Dialog.dialog_footer>
      </Dialog.dialog_content>
    </Dialog.dialog>
    """
  end

  defp delete_title(%{kind: "project", name: name}),
    do: gettext("Delete the project “%{name}”?", name: name)

  defp delete_title(%{name: name}), do: gettext("Delete the chat “%{name}”?", name: name)

  defp delete_description("project"),
    do:
      gettext(
        "Its chats, designs and running environments are deleted with it. This cannot be undone. An archived project can be restored."
      )

  defp delete_description(_conversation),
    do: gettext("This cannot be undone. An archived chat can be restored.")

  @doc false
  def removes(_kind, id),
    do: LiveOptimistic.shows(item_group(id), value: "removed", attribute: "data-removed")

  defp item_group(id), do: "rail-item-#{id}"

  attr :archived, :map,
    default: nil,
    doc:
      "`%{projects, conversations}` once opened, with `status: :reading | :failed` until read; " <>
        "`nil` while closed, so nothing is read."

  @doc "The one Archived entry at the bottom of the rail, and its list when open."
  def archived_entry(assigns) do
    ~H"""
    <section data-part="rail-archived" class="mt-ax-100">
      <Separator.separator class="mb-ax-75" />
      <button
        type="button"
        id="studio-rail-archived-toggle"
        phx-click="toggle_archived"
        aria-expanded={to_string(@archived != nil)}
        aria-controls="studio-rail-archived-list"
        class={[
          "flex w-full min-w-0 items-center gap-ax-100 rounded-md px-ax-100 py-ax-75 text-left text-muted-foreground",
          Type.at(:body),
          "ax-transition ax-wash-hover hover:text-accent-foreground ax-focus"
        ]}
      >
        <.icon name="lucide-archive" class="size-4 shrink-0" />
        <span class="min-w-0 flex-1 truncate">{gettext("Archived")}</span>
        <.icon
          name="lucide-chevron-right"
          class={["size-3.5 shrink-0 ax-transition", @archived && "rotate-90"]}
        />
      </button>

      <ul
        :if={@archived}
        id="studio-rail-archived-list"
        class="pb-ax-75"
        aria-busy={to_string(@archived[:status] == :reading)}
      >
        <li
          :for={project <- @archived.projects}
          id={"studio-rail-archived-#{project.id}"}
          {removes("project", project.id)}
          data-part="archived-project"
          data-project-id={project.id}
          class="flex min-w-0 items-center gap-ax-50 py-ax-50 pe-ax-50 ps-ax-100"
        >
          <.icon name="lucide-folder" class="size-4 shrink-0 text-muted-foreground" />
          <span class={["min-w-0 flex-1 truncate", Type.at(:body)]}>{project.name}</span>
          <.archived_actions kind="project" id={project.id} name={project.name} />
        </li>
        <li
          :for={thread <- @archived.conversations}
          id={"studio-rail-archived-#{thread.id}"}
          {removes("conversation", thread.id)}
          data-part="archived-conversation"
          data-conversation-id={thread.id}
          class="flex min-w-0 items-center gap-ax-50 py-ax-50 pe-ax-50 ps-ax-100"
        >
          <.icon name="lucide-message-square" class="size-4 shrink-0 text-muted-foreground" />
          <span class={["min-w-0 flex-1 truncate", Type.at(:body)]}>
            {thread.title || Presenter.untitled()}
          </span>
          <.archived_actions kind="conversation" id={thread.id} name={thread.title} />
        </li>
        <li
          :if={@archived[:status] == :failed}
          data-part="archived-unread"
          class={["px-ax-100 py-ax-50 text-muted-foreground", Type.at(:body)]}
        >
          {gettext("The archive could not be read.")}
        </li>
        <li
          :if={!@archived[:status] and @archived.projects == [] and @archived.conversations == []}
          data-part="archived-empty"
          class={["px-ax-100 py-ax-50 text-muted-foreground", Type.at(:body)]}
        >
          {gettext("Nothing archived.")}
        </li>
      </ul>
    </section>
    """
  end

  attr :kind, :string, required: true
  attr :id, :string, required: true
  attr :name, :string, default: nil

  defp archived_actions(assigns) do
    ~H"""
    <Button.button
      type="button"
      variant="ghost"
      size="icon-sm"
      data-part="restore-item"
      aria-label={gettext("Restore %{name}", name: @name || Presenter.untitled())}
      title={gettext("Restore")}
      id={"studio-rail-restore-#{@id}"}
      phx-value-kind={@kind}
      phx-value-id={@id}
      {LiveOptimistic.remove("restore_rail_item", item_group(@id), attribute: "data-pressed")}
    >
      <.icon name="lucide-archive-restore" class="size-4" />
    </Button.button>
    <Button.button
      type="button"
      variant="ghost"
      size="icon-sm"
      data-part="delete-item"
      aria-label={gettext("Delete %{name}", name: @name || Presenter.untitled())}
      title={gettext("Delete")}
      phx-click={JS.push("ask_rail_delete", value: %{kind: @kind, id: @id})}
    >
      <.icon name="lucide-trash" class="size-4" />
    </Button.button>
    """
  end
end
