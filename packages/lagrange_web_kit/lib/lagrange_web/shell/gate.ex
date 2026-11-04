defmodule LagrangeWeb.Shell.Gate do
  @moduledoc """
  Draws any gate's Ask (`web-shell/FR-393`): a dialog, inline form, cards or
  buttons, or the pane registered for its kind (`web-shell/FR-402`).
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.Declarations, only: [label: 1, refusal: 1]
  alias LagrangeWeb.Shell.Gate.Fields
  alias LagrangeWeb.Shell.Pane
  alias LagrangeWeb.Shell.Panes
  alias LagrangeWeb.Shell.UI.Button
  alias LagrangeWeb.Shell.UI.Dialog

  @variants %{primary: "default", secondary: "secondary", danger: "destructive"}

  attr :ask, :map, required: true
  attr :panes, Panes, default: %Panes{}
  attr :params, :map, default: %{}
  attr :error, :map, default: nil
  attr :facts, :map, default: nil
  attr :id, :string, default: nil
  attr :on_decide, :string, default: "gate_decide"
  attr :target, :any, default: nil

  def gate(assigns) do
    case renderer(assigns.ask, assigns.panes) do
      nil ->
        Pane.missing("ask kind", assigns.ask.kind)
        generic(assigns)

      module ->
        Pane.draw(module, assigns)
    end
  end

  @doc "The pane registered for `kind`, drawn with `facts` and no Ask."
  attr :kind, :atom, required: true
  attr :panes, Panes, default: %Panes{}
  attr :facts, :map, default: nil

  def registered(assigns) do
    if module = Panes.ask(assigns.panes, assigns.kind), do: Pane.draw(module, assigns), else: ~H""
  end

  defp renderer(%{render: module}, _panes) when module != nil and is_atom(module), do: module

  defp renderer(%{kind: kind}, panes), do: Panes.ask(panes, kind)

  defp generic(assigns) do
    errors = errors(assigns.error)

    assigns =
      assigns
      |> assign(:id, assigns.id || "gate-#{assigns.ask.gate_id}")
      |> assign(:as, assigns.ask.as || :inline)
      |> assign(:errors, errors)
      |> assign(:form, to_form(assigns.params, errors: form_errors(errors)))

    ~H"""
    <.frame as={@as} id={@id}>
      <.surface
        id={@id}
        as={@as}
        ask={@ask}
        form={@form}
        errors={@errors}
        on_decide={@on_decide}
        target={@target}
        panes={@panes}
      />
    </.frame>
    """
  end

  attr :id, :string, required: true
  attr :as, :atom, required: true
  slot :inner_block, required: true

  defp frame(%{as: :modal} = assigns) do
    ~H"""
    <Dialog.dialog_content id={"#{@id}-dialog"} open aria-labelledby={"#{@id}-title"}>
      {render_slot(@inner_block)}
    </Dialog.dialog_content>
    """
  end

  defp frame(assigns), do: ~H"{render_slot(@inner_block)}"

  attr :id, :string, required: true
  attr :as, :atom, required: true
  attr :ask, :map, required: true
  attr :form, :any, required: true
  attr :errors, :list, required: true
  attr :on_decide, :string, required: true
  attr :target, :any, default: nil
  attr :panes, Panes, default: %Panes{}

  defp surface(assigns) do
    ~H"""
    <div
      id={@id}
      data-part="gate"
      data-as={@as}
      data-kind={@ask.kind}
      class="flex flex-col gap-ax-100"
    >
      <Dialog.dialog_header :if={@as != :buttons or @ask.label}>
        <Dialog.dialog_title id={"#{@id}-title"}>{label(@ask.label)}</Dialog.dialog_title>
        <Dialog.dialog_description :if={@ask.description not in [nil, ""]}>
          {label(@ask.description)}
        </Dialog.dialog_description>
      </Dialog.dialog_header>
      <.form
        for={@form}
        id={"#{@id}-form"}
        phx-submit={@on_decide}
        phx-target={@target}
        class="flex flex-col gap-ax-100"
      >
        <input type="hidden" name="gate_id" value={@ask.gate_id} />
        <%= if @as != :buttons do %>
          <Fields.input_field :for={input <- @ask.inputs} input={input} form={@form} errors={@errors} />
          <Fields.choice_field
            :for={choice <- @ask.choices}
            choice={choice}
            form={@form}
            errors={@errors}
            cards?={@as == :choice}
            panes={@panes}
          />
        <% end %>
        <Fields.message field={:action} errors={@errors} />
        <div class="flex flex-wrap justify-end gap-ax-075">
          <Button.button
            :for={action <- @ask.actions}
            type="submit"
            name="action"
            value={action.name}
            variant={variant(action.style)}
            data-part="gate-action"
            data-action={action.name}
            data-style={action.style}
            formnovalidate={action.inputs == []}
          >
            {label(action.label || words(action.name))}
          </Button.button>
        </div>
      </.form>
    </div>
    """
  end

  defp variant(style), do: Map.get(@variants, style, "secondary")

  defp errors(nil), do: []

  defp errors(%{errors: errors}) do
    for {field, message} <- errors, do: {to_atom(field), refusal(message)}
  end

  defp form_errors(errors), do: for({field, message} <- errors, do: {field, {message, []}})

  defp to_atom(field) when is_atom(field), do: field
  defp to_atom(field), do: String.to_existing_atom(field)

  defp words(name), do: name |> to_string() |> String.replace("_", " ") |> String.capitalize()
end
