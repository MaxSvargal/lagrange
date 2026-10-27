defmodule LagrangeWeb.Shell.MessageAttachments do
  @moduledoc """
  The files a sent message carried, under its bubble (`studio/FR-028`): a
  thumbnail for an image, an icon and the name otherwise. Each opens the
  composer's attachment viewer, paged across this message's files; one the
  project no longer holds is named as removed.
  """
  @moduledoc tier: :internal
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]

  alias LagrangeWeb.Shell.Type

  attr :attachments, :list, required: true, doc: "`%{\"id\", \"filename\", \"media_type\"}` maps."

  attr :renderable_types, :list,
    default: LagrangeWeb.AssetController.render_inline(),
    doc: "The kinds drawn as thumbnails."

  def list(assigns) do
    assigns = assign(assigns, :attachments, Enum.filter(assigns.attachments, &is_map/1))

    ~H"""
    <ul
      :if={@attachments != []}
      data-part="message-attachments"
      data-attachment-group
      class="flex flex-wrap justify-end gap-ax-100"
    >
      <li
        :for={attachment <- @attachments}
        data-part="message-attachment"
        data-asset-id={attachment["id"]}
      >
        <span
          :if={attachment["removed"]}
          data-part="message-attachment-removed"
          title={attachment["filename"]}
          class={"flex items-center gap-ax-75 rounded-lg border border-dashed border-input p-ax-50 pe-ax-100 text-muted-foreground #{Type.at(:prose)}"}
        >
          <.icon name="lucide-file-x" class="size-5 shrink-0" />
          {gettext("File removed")}
        </span>
        <button
          :if={!attachment["removed"]}
          type="button"
          data-attachment-view
          data-attachment-src={"/workspace/assets/#{attachment["id"]}"}
          data-attachment-name={attachment["filename"]}
          data-attachment-kind={if image?(attachment, @renderable_types), do: "image", else: "file"}
          class="ax-transition flex items-center gap-ax-100 rounded-lg border border-input bg-muted/40 p-ax-50 ax-focus hover:opacity-80"
        >
          <span class="sr-only">{gettext("Preview %{name}", name: attachment["filename"])}</span>
          <img
            :if={image?(attachment, @renderable_types)}
            src={"/workspace/assets/#{attachment["id"]}"}
            alt={attachment["filename"]}
            loading="lazy"
            data-part="message-attachment-preview"
            class="size-16 rounded-md object-cover"
          />
          <span
            :if={not image?(attachment, @renderable_types)}
            class="flex items-center gap-ax-75 pe-ax-75 text-muted-foreground"
          >
            <.icon name="lucide-file" class="ms-ax-50 size-5 shrink-0" />
            <span
              data-part="message-attachment-name"
              class={"max-w-40 truncate text-foreground #{Type.at(:prose)}"}
            >
              {attachment["filename"]}
            </span>
          </span>
        </button>
      </li>
    </ul>
    """
  end

  defp image?(attachment, types), do: attachment["media_type"] in types
end
