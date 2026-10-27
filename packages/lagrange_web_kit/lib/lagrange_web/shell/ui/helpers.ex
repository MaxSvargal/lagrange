defmodule LagrangeWeb.Shell.UI.Helpers do
  @moduledoc false
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use Phoenix.Component

  import Phoenix.Component

  alias Phoenix.HTML.FormField

  @doc """
  Prepares form-related assigns for use in an input component.

  When a `:field` (a `%Phoenix.HTML.FormField{}`) is given, `:id`, `:name`, `:value`,
  and `:errors` are derived from it, though explicit assigns still take precedence.

  In all cases, falls back to `:"default-value"` when the resulting value is `nil`,
  `""`, or `[]`.
  """
  def prepare_assign(%{field: %FormField{} = field} = assigns) do
    assigns
    |> assign(field: nil, id: assigns[:id] || field.id)
    |> assign(:errors, Enum.map(field.errors, &translate_error(&1)))
    |> assign(
      :name,
      assigns[:name] || if(assigns[:multiple], do: field.name <> "[]", else: field.name)
    )
    |> assign(:value, if(is_nil(assigns[:value]), do: field.value, else: assigns[:value]))
    |> prepare_assign()
  end

  # use default value if value is not provided or empty
  def prepare_assign(assigns) do
    value =
      if assigns[:value] in [nil, "", []] do
        assigns[:"default-value"]
      else
        assigns[:value]
      end

    assign(assigns, value: value)
  end

  @doc """
  Returns the translated error messages for a form field.

  Returns `[]` when given anything other than a `%Phoenix.HTML.FormField{}`.
  """
  def field_errors(%FormField{} = field) do
    Enum.map(field.errors, &translate_error(&1))
  end

  def field_errors(_), do: []

  @doc """
  Returns `true` when the given form field has one or more errors.
  """
  def has_error?(%FormField{} = field) do
    not Enum.empty?(field.errors)
  end

  def has_error?(_field), do: false

  @doc """
  The `JS` command a native component's `on-*` attribute runs, for its
  `data-on-*` attribute (`assets/js/ui/events.js` runs it). An event name is
  pushed to the server; a `Phoenix.LiveView.JS` is run as given; `nil` is none.
  """
  def command(nil), do: nil
  def command(event) when is_binary(event), do: Phoenix.LiveView.JS.push(event)
  def command(%Phoenix.LiveView.JS{} = js), do: js

  @field_face "flex w-full rounded-md border border-border-translucent ax-input-fill shadow-input " <>
                "placeholder:text-placeholder ax-focus disabled:cursor-not-allowed disabled:opacity-50"

  @doc """
  Classes of a single-line field, as `UI.Input` draws it.

  A translucent edge and a faint top shade, with `--ax-shadow-input`. No
  state moves its glyphs; `ax-focus` draws the ring outside the box.
  """
  def input_class(size \\ "default")

  def input_class(size) do
    @field_face <>
      " text-sm " <>
      field_geometry(size) <> "file:border-0 file:bg-transparent file:text-sm file:font-medium"
  end

  # `"sm"` is the studio's dense control step: the type stays `text-sm` and only
  # the box tightens, for panels that stack many fields.
  defp field_geometry("sm"), do: "h-control-85 px-ax-100 "
  defp field_geometry(_default), do: "h-control-100 px-ax-200 "

  @doc """
  Classes of a multi-line field; `input_class/0`'s focus rule applies. Height
  comes from `rows`, with a `control-500` floor.

  The `"bare"` face is a field inside a surface that draws the edge, fill and
  focus ring itself, as the composer's block does: no box, no floor.
  """
  def textarea_class(type \\ "sm", face \\ "field")

  def textarea_class(type, "bare") do
    "flex w-full resize-none bg-transparent placeholder:text-placeholder " <>
      "disabled:cursor-not-allowed disabled:opacity-50 #{field_type(type)}"
  end

  def textarea_class(type, _field) do
    "#{@field_face} min-h-control-500 px-ax-200 py-ax-100 #{field_type(type)}"
  end

  # The type is an argument, not a call-site class: TwMerge 0.1.1 does not
  # know `text-body`, so a class would add a second size instead of replacing
  # `text-sm`. `"body"` is the composer's 16px prose step.
  defp field_type("body"), do: "text-body"
  defp field_type("prompt"), do: "text-prompt"
  defp field_type(_sm), do: "text-sm"

  @doc """
  Renders a dynamic tag based on the `tag` attribute, which can be a string or a
  function component.

  Wraps Phoenix LiveView's `dynamic_tag/1`, which only supports string tags.

  ## Examples

  ```heex
  <.dynamic tag={@tag} class="bg-primary text-primary-foreground">
     Hello World
  </.dynamic>
  ```
  """
  def dynamic(%{tag: name} = assigns) when is_function(name, 1) do
    assigns = Map.delete(assigns, :tag)
    name.(assigns)
  end

  def dynamic(assigns) do
    name = assigns[:tag] || "div"

    assigns =
      assigns
      |> Map.delete(:tag)
      |> assign(:tag_name, name)
      |> assign(:name, name)

    dynamic_tag(assigns)
  end

  # Translate error message
  # borrowed from https://github.com/petalframework/petal_components/blob/main/lib/petal_components/field.ex#L414
  defp translate_error({msg, opts}) do
    config_translator = get_translator_from_config() || (&fallback_translate_error/1)

    config_translator.({msg, opts})
  end

  defp fallback_translate_error({msg, opts}) do
    Enum.reduce(opts, msg, fn {key, value}, acc ->
      try do
        String.replace(acc, "%{#{key}}", to_string(value))
      rescue
        e ->
          IO.warn(
            """
            the fallback message translator for the form_field_error function cannot handle the given value.

            Hint: you can set up the `error_translator_function` to route all errors to your application helpers:

              config :lagrange_web_kit, :error_translator_function, {LagrangeWeb.Shell.CoreComponents, :translate_error}

            Given value: #{inspect(value)}

            Exception: #{Exception.message(e)}
            """,
            __STACKTRACE__
          )

          "invalid value"
      end
    end)
  end

  defp get_translator_from_config do
    case Lagrange.Config.get_env(:lagrange_web_kit, :error_translator_function) do
      {module, function} -> &apply(module, function, [&1])
      nil -> nil
    end
  end
end
