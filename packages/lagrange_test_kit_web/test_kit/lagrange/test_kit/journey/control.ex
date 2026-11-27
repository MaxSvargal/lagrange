if Mix.env() == :test do
  defmodule LagrangeWeb.Journey.Control do
    @moduledoc """
    The control a journey's `press` names on a drawn page (`verification/FR-034`): the one
    element a CSS selector matches, or the one button or submit input whose text is the
    label; and what pressing it does, a click or the submit of the form that holds it.
    """
    @moduledoc tier: :internal

    @labelled "button, input[type=submit]"

    @typedoc "A CSS selector, or the text of a button."
    @type target() :: String.t() | {:text, String.t()}

    @typedoc "The element's selector and text filter, or the form's selector and the button's own value."
    @type press() ::
            {:click, String.t(), Regex.t() | nil}
            | {:submit, String.t(), %{String.t() => String.t()}}

    @doc "A `press` step's arguments as its target and the values it fills."
    @spec target([term()]) :: {target(), keyword()}
    def target([css | rest]) when is_binary(css), do: {css, List.first(rest) || []}

    def target([[{:text, label} | values] | rest]),
      do: {{:text, label}, values ++ (List.first(rest) || [])}

    @doc "What pressing `target` on the page `html` does, or why it cannot be pressed."
    @spec find(String.t(), target()) :: {:ok, press()} | {:error, String.t()}
    def find(html, target) do
      page = LazyHTML.from_fragment(html)

      case drawn(page, target) do
        [control] -> press(page, control, target)
        [] -> {:error, "no #{what(target)} is drawn"}
        many -> {:error, "#{length(many)} are drawn, and a press needs one #{what(target)}"}
      end
    end

    defp drawn(page, {:text, label}),
      do: page |> LazyHTML.query(@labelled) |> Enum.filter(&(label(&1) == squish(label)))

    defp drawn(page, css), do: page |> LazyHTML.query(css) |> Enum.to_list()

    defp what({:text, label}), do: "button that reads #{inspect(label)}"
    defp what(css), do: "element that matches #{css}"

    defp label(control) do
      if tag(control) == "input",
        do: control |> attribute("value") |> to_string() |> squish(),
        else: control |> LazyHTML.text() |> squish()
    end

    defp squish(text), do: text |> String.split() |> Enum.join(" ")

    defp press(page, control, target) do
      form = if submits?(control), do: form(page, control)

      cond do
        form == nil -> {:ok, click(control, target)}
        selector = form_selector(page, form) -> {:ok, {:submit, selector, own_value(control)}}
        true -> {:error, "its form has no id and shares its phx-submit with another"}
      end
    end

    defp submits?(control) do
      case {tag(control), attribute(control, "type")} do
        {"button", type} -> type in [nil, "submit"]
        {"input", type} -> type in ["submit", "image"]
        _other -> false
      end
    end

    defp form(page, control) do
      case attribute(control, "form") do
        nil -> enclosing(control)
        id -> page |> LazyHTML.query(~s(form[id="#{id}"])) |> Enum.at(0)
      end
      |> submittable()
    end

    defp enclosing(node) do
      parent = LazyHTML.parent_node(node)

      cond do
        Enum.empty?(parent) -> nil
        tag(parent) == "form" -> parent
        true -> enclosing(parent)
      end
    end

    defp submittable(nil), do: nil
    defp submittable(form), do: if(attribute(form, "phx-submit"), do: form)

    defp form_selector(page, form) do
      event = ~s(form[phx-submit="#{escape(attribute(form, "phx-submit"))}"])

      cond do
        id = attribute(form, "id") -> ~s(form[id="#{escape(id)}"])
        page |> LazyHTML.query(event) |> Enum.count() == 1 -> event
        true -> nil
      end
    end

    defp click(control, {:text, label}) do
      if tag(control) == "input" do
        {:click, ~s(input[type=submit][value="#{escape(attribute(control, "value"))}"]), nil}
      else
        {:click, "button", Regex.compile!("\\A" <> Regex.escape(squish(label)) <> "\\z")}
      end
    end

    defp click(_control, css), do: {:click, css, nil}

    defp own_value(control) do
      case attribute(control, "name") do
        nil -> %{}
        name -> %{name => attribute(control, "value") || ""}
      end
    end

    defp tag(node), do: node |> LazyHTML.tag() |> List.first()
    defp attribute(node, name), do: node |> LazyHTML.attribute(name) |> List.first()
    defp escape(value), do: String.replace(value, ["\\", "\""], &("\\" <> &1))
  end
end
