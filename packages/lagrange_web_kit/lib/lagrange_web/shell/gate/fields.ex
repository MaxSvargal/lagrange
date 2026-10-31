defmodule LagrangeWeb.Shell.Gate.Fields do
  @moduledoc "The input and choice fields of `LagrangeWeb.Shell.Gate`'s generic form."
  @moduledoc tier: :internal
  use Phoenix.Component

  import LagrangeWeb.Shell.Declarations, only: [label: 1]

  alias LagrangeWeb.Shell.Artifact
  alias LagrangeWeb.Shell.Panes
  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.Form
  alias LagrangeWeb.Shell.UI.Input
  alias LagrangeWeb.Shell.UI.Switch
  alias LagrangeWeb.Shell.UI.Textarea

  @textarea_after 200

  attr :input, :map, required: true
  attr :form, :any, required: true
  attr :errors, :list, required: true

  def input_field(assigns) do
    input = assigns.input
    field = assigns.form[input.name]

    assigns =
      assigns
      |> assign(:field, field)
      |> assign(:value, value(field.value, input.default))
      |> assign(:constraints, input.constraints || [])

    ~H"""
    <Form.form_item data-part="gate-field" data-field={@input.name}>
      <Form.form_label for={@field.id}>{label(@input.label)}</Form.form_label>
      <.control input={@input} field={@field} value={@value} constraints={@constraints} />
      <.message field={@input.name} errors={@errors} />
    </Form.form_item>
    """
  end

  attr :input, :map, required: true
  attr :field, :any, required: true
  attr :value, :any, required: true
  attr :constraints, :list, required: true

  defp control(%{input: %{type: type}} = assigns) when type in [:integer, :float] do
    ~H"""
    <Input.input
      type="number"
      id={@field.id}
      name={@field.name}
      value={@value}
      min={@constraints[:min]}
      max={@constraints[:max]}
      step={if @input.type == :float, do: "any"}
      required={not @input.optional?}
    />
    """
  end

  defp control(%{input: %{type: :boolean}} = assigns) do
    ~H"""
    <Switch.switch id={@field.id} name={@field.name} checked={@value in [true, "true"]} />
    """
  end

  defp control(assigns) do
    if (assigns.constraints[:max_length] || 0) > @textarea_after do
      ~H"""
      <Textarea.textarea
        id={@field.id}
        name={@field.name}
        value={@value}
        maxlength={@constraints[:max_length]}
        required={not @input.optional?}
      />
      """
    else
      ~H"""
      <Input.input
        type="text"
        id={@field.id}
        name={@field.name}
        value={@value}
        maxlength={@constraints[:max_length]}
        minlength={@constraints[:min_length]}
        required={not @input.optional?}
      />
      """
    end
  end

  attr :choice, :map, required: true
  attr :form, :any, required: true
  attr :errors, :list, required: true
  attr :cards?, :boolean, default: false
  attr :panes, Panes, default: %Panes{}

  def choice_field(assigns) do
    choice = assigns.choice
    field = assigns.form[choice.name]
    picked = field.value |> value(choice.default) |> List.wrap() |> Enum.map(&to_string/1)

    assigns =
      assigns
      |> assign(:field, field)
      |> assign(:picked, picked)
      |> assign(:type, if(choice.many?, do: "checkbox", else: "radio"))
      |> assign(:name, if(choice.many?, do: field.name <> "[]", else: field.name))
      |> assign(:variants?, Enum.any?(choice.options, &Map.get(&1, :artifact)))

    ~H"""
    <fieldset data-part="gate-choice" data-field={@choice.name} class="flex flex-col gap-ax-075">
      <legend class={Type.at(:label)}>{label(@choice.label)}</legend>
      <div class={
        cond do
          @variants? -> "grid grid-cols-[repeat(auto-fit,minmax(min(100%,14rem),1fr))] gap-ax-100"
          @cards? -> "grid grid-cols-2 gap-ax-100"
          true -> "flex flex-col gap-ax-050"
        end
      }>
        <label
          :for={option <- @choice.options}
          data-part="gate-option"
          data-option={option.id}
          class={
            if @cards? or @variants?,
              do:
                "flex cursor-pointer flex-col gap-ax-050 rounded-md border border-border p-ax-075 has-checked:border-foreground/25 has-checked:bg-foreground/5",
              else: "flex cursor-pointer items-center gap-ax-075"
          }
        >
          <Artifact.artifact :if={option[:artifact]} artifact={option.artifact} panes={@panes} />
          <img
            :if={option[:preview] && !option[:artifact]}
            src={option.preview}
            alt=""
            class="aspect-video w-full rounded-sm object-cover"
          />
          <span class="flex items-center gap-ax-075">
            <input
              type={@type}
              name={@name}
              value={option.id}
              checked={option.id in @picked}
              required={@type == "radio" and not @choice.optional?}
            />
            <span>{label(option.label)}</span>
          </span>
        </label>
      </div>
      <.message field={@choice.name} errors={@errors} />
    </fieldset>
    """
  end

  attr :field, :atom, required: true
  attr :errors, :list, required: true

  def message(assigns) do
    assigns = assign(assigns, :messages, Keyword.get_values(assigns.errors, assigns.field))

    ~H"""
    <Form.form_message
      :if={@messages != []}
      errors={@messages}
      data-part="gate-error"
      data-field={@field}
    />
    """
  end

  defp value(given, default) when given in [nil, "", []], do: default
  defp value(given, _default), do: given
end
