defmodule LagrangeWeb.Shell.MentionMenu do
  @moduledoc """
  The composer's mention offer (`studio/FR-278`): a listbox of the handles this
  conversation has now, each beside the words the transcript uses for it,
  hidden until an `@` is typed where a mention can start. No handle, no
  markup.

  Filtering and keys are the `.Mentions` hook's (`typeahead.js` with the `@`
  trigger), on the client. The server splits the sent text again against the
  handles it reads then; the offer is a convenience, never the addressing.
  """
  @moduledoc tier: :internal
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  alias LagrangeWeb.Shell.Type

  attr :handles, :list,
    default: [],
    doc: "`[%{handle:, words:}]` from the product's mention offer."

  def menu(assigns) do
    ~H"""
    <div
      :if={@handles != []}
      id="studio-mentions"
      data-part="mentions"
      data-field="studio-composer-prompt"
      data-trigger="@"
      phx-hook=".Mentions"
      hidden
      class="rounded-md border border-border bg-popover p-ax-050 text-popover-foreground"
    >
      <ul
        id="studio-mentions-list"
        role="listbox"
        aria-label={gettext("Who to send it to")}
        class="flex flex-col gap-ax-025"
      >
        <li
          :for={handle <- @handles}
          id={"studio-mention-#{handle.handle}"}
          role="option"
          aria-selected="false"
          data-handle={handle.handle}
          data-option={handle.handle}
          class={[
            "ax-transition flex cursor-pointer items-baseline gap-ax-100 rounded px-ax-075 py-ax-050 data-[active]:bg-accent data-[active]:text-accent-foreground",
            Type.at(:body)
          ]}
        >
          <span class="font-mono">@{handle.handle}</span>
          <span class="text-muted-foreground">{handle.words}</span>
        </li>
      </ul>
      <p
        data-part="mentions-empty"
        hidden
        class={["px-ax-075 py-ax-050 text-muted-foreground", Type.at(:body)]}
      >
        {gettext("Nobody here goes by that name. Send it and it goes as written.")}
      </p>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Mentions">
      import hook from "@/js/studio/composer/typeahead.js";
      export default hook;
    </script>
    """
  end
end
