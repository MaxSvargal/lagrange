defmodule LagrangeWeb.Shell.Suggestions do
  @moduledoc """
  The row of suggestions above the composer: the
  engine's actions, each firing its own control's event, then the agent's
  sentences, each with an edit control. A model's words are text only.
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]

  alias LagrangeWeb.Shell.UI.Button

  @events %{
    choose: "select_design_variant",
    build: "approve_fullstack_handoff",
    add_pages: "generate_remaining_pages"
  }

  @doc "An entry's words in the person's language."
  @spec label(tuple()) :: String.t()
  def label({:action, :choose, %{ordinal: ordinal}, _msgid}),
    do: dgettext("studio", "Choose design %{ordinal}", ordinal: ordinal)

  def label({:action, :build, %{only: true}, _msgid}),
    do: dgettext("studio", "Build with this page only")

  def label({:action, :build, _args, _msgid}), do: dgettext("studio", "Build the app")

  def label({:action, :add_pages, _args, _msgid}), do: dgettext("studio", "Add other pages")
  def label({:sentence, _id, _index, label, _message}), do: label

  attr :entries, :list, default: [], doc: "The product's next-step suggestions."

  def suggestions(assigns) do
    ~H"""
    <div
      :if={@entries != []}
      id="studio-suggestions"
      data-part="suggestions"
      role="group"
      aria-label={dgettext("studio", "What you might do next")}
      phx-hook=".SuggestionRow"
      class="ax-edge-fade mb-ax-100 flex flex-nowrap items-center gap-ax-100"
    >
      <.entry :for={entry <- @entries} entry={entry} />
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".SuggestionRow">
      import hook from "@/js/studio/suggestions/suggestion_row.js";
      export default hook;
    </script>
    """
  end

  attr :entry, :any, required: true

  defp entry(%{entry: {:action, kind, args, _msgid}} = assigns) do
    assigns =
      assign(assigns,
        kind: kind,
        event: event(kind, args),
        args: args,
        label: label(assigns.entry)
      )

    ~H"""
    <Button.button
      type="button"
      variant="tint"
      size="sm"
      data-part="suggestion"
      data-kind={@kind}
      data-ordinal={@args[:ordinal]}
      phx-click={@event}
      phx-value-variant-id={@args[:variant_id]}
      title={@args[:direction]}
      class="shrink-0"
    >
      <span class="whitespace-nowrap">{@label}</span>
    </Button.button>
    """
  end

  defp entry(%{entry: {:sentence, id, index, label, message}} = assigns) do
    assigns =
      assign(assigns,
        id: id,
        index: index,
        label: label,
        message: message,
        described: "suggestion-#{id}-#{index}"
      )

    ~H"""
    <span class="group/suggestion inline-flex shrink-0 items-center">
      <Button.button
        type="button"
        variant="tint"
        size="sm"
        data-part="suggestion"
        data-kind="sentence"
        phx-click="take_suggestion"
        phx-value-id={@id}
        phx-value-index={@index}
        aria-describedby={@message != @label && @described}
        class="group-hover/suggestion:rounded-r-none group-focus-within/suggestion:rounded-r-none"
      >
        <span class="whitespace-nowrap">{@label}</span>
      </Button.button>
      <Button.button
        type="button"
        variant="tint"
        size="icon-sm"
        data-part="suggestion-edit"
        phx-click="edit_suggestion"
        phx-value-id={@id}
        phx-value-index={@index}
        aria-label={dgettext("studio", "Edit before sending: %{label}", label: @label)}
        class="ml-px hidden rounded-l-none group-hover/suggestion:inline-flex group-focus-within/suggestion:inline-flex"
      >
        <.icon name="lucide-pencil" class="size-3.5" />
      </Button.button>
      <span :if={@message != @label} id={@described} class="sr-only">{@message}</span>
    </span>
    """
  end

  defp event(:build, %{only: true}), do: "decline_page_collection"
  defp event(kind, _args), do: Map.fetch!(@events, kind)
end
