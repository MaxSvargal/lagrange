defmodule LagrangeWeb.Shell.UI.Textarea do
  @moduledoc """
  Implementation of a textarea component for multi-line text input.

  ## Examples:

      <.textarea field={f[:description]} placeholder="Type your message here" />
      <.textarea rows="6" placeholder="Add your comments" value={@description} />
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  Renders a form textarea.

  ## Options

  * `:id` - The id to use for the textarea
  * `:name` - The name to use for the textarea
  * `:value` - The value to pre-populate the textarea with
  * `:field` - A form field struct to build the textarea from
  * `:class` - Additional CSS classes to apply
  * `:rows` - Number of visible text lines (passed through as rest)
  * `:placeholder` - Placeholder text (passed through as rest)
  * `:disabled` - Whether the textarea is disabled (passed through as rest)
  * `:required` - Whether the textarea is required (passed through as rest)
  """
  attr :id, :any, default: nil
  attr :name, :any, default: nil
  attr :value, :any

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :class, :any, default: nil

  attr :text_size, :string,
    default: "sm",
    values: ~w(sm body prompt),
    doc:
      "The type step: `sm` for a form field, `body` for prose written at reading size, " <>
        "`prompt` for the composer's 16px on the reference's tighter leading."

  attr :face, :string,
    default: "field",
    values: ~w(field bare),
    doc: "`bare` draws no box, for a field whose surrounding surface draws one."

  # Non-global attributes must be listed, or `:global` drops them.
  attr :rest, :global,
    include: ~w(disabled form rows cols placeholder readonly required maxlength minlength)

  def textarea(assigns) do
    assigns = prepare_assign(assigns)

    ~H"""
    <textarea
      id={@id}
      name={@name}
      class={
        classes([
          textarea_class(@text_size, @face),
          @class
        ])
      }
      {@rest}
    ><%= Phoenix.HTML.Form.normalize_value("textarea", @value) %></textarea>
    """
  end
end
