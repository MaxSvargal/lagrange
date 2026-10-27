defmodule LagrangeWeb.Shell.SlashCommandMenu do
  @moduledoc """
  The composer's slash-command offer: a listbox of the commands the server says
  apply to this conversation, each with its description, hidden until a `/`
  starts the field. No command, no markup.

  Filtering and keys are the `.SlashCommands` hook's (`typeahead.js`, keyed by
  `data-trigger`), on the client, so typing never round-trips. The server re-checks a sent command; the offer is a
  convenience, never the authorisation.
  """
  @moduledoc tier: :internal
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  alias LagrangeWeb.Shell.Type

  attr :commands, :list,
    default: [],
    doc: "`[%{name:, description:}]` from the product's slash commands."

  def menu(assigns) do
    ~H"""
    <div
      :if={@commands != []}
      id="studio-slash-commands"
      data-part="slash-commands"
      data-field="studio-composer-prompt"
      data-trigger="/"
      phx-hook=".SlashCommands"
      hidden
      class="rounded-md border border-border bg-popover p-ax-050 text-popover-foreground"
    >
      <ul
        id="studio-slash-commands-list"
        role="listbox"
        aria-label={gettext("Commands")}
        class="flex flex-col gap-ax-025"
      >
        <li
          :for={command <- @commands}
          id={"studio-slash-command-#{command.name}"}
          role="option"
          aria-selected="false"
          data-command={command.name}
          data-option={command.name}
          class={[
            "ax-transition flex cursor-pointer flex-col rounded px-ax-075 py-ax-050 data-[active]:bg-accent data-[active]:text-accent-foreground",
            Type.at(:body)
          ]}
        >
          <span class="font-mono">/{command.name}</span>
          <span class="text-muted-foreground">{description(command)}</span>
        </li>
      </ul>
      <p
        data-part="slash-commands-empty"
        hidden
        class={["px-ax-075 py-ax-050 text-muted-foreground", Type.at(:body)]}
      >
        {gettext("No command matches. Send it and it goes as a sentence.")}
      </p>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".SlashCommands">
      import hook from "@/js/studio/composer/typeahead.js";
      export default hook;
    </script>
    """
  end

  defp description(%{name: "brief"}),
    do: gettext("Start a new brief, or hold it behind this run.")

  defp description(%{name: "new-design"}), do: gettext("Add one more design to this run.")

  defp description(%{name: "template-save"}),
    do: gettext("Save these pages into the template this conversation edits.")

  defp description(command), do: command.description
end
