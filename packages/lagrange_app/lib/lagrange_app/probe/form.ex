defmodule LagrangeApp.Probe.Form do
  @moduledoc """
  A rendered form read, varied and serialized as a browser does, and what
  each submission must answer (`agents/FR-315`).
  """

  @compile {:no_warn_undefined, [LazyHTML]}

  @framework ["** (", "Bread Crumbs", "Error returned from:", "Stacktrace", "(stdlib "]
  @skipped ~w(submit button reset image file)

  @doc "The named, enabled controls of `form` (a `LazyHTML` node), in document order."
  def controls(form) do
    labelled = form |> LazyHTML.query("label[for]") |> LazyHTML.attribute("for") |> MapSet.new()
    wrapped = form |> LazyHTML.query("label input, label select, label textarea") |> names()

    form
    |> LazyHTML.query("input, select, textarea")
    |> Enum.flat_map(fn node ->
      name = attribute(node, "name")
      type = String.downcase(attribute(node, "type", "text"))
      tag = node |> LazyHTML.tag() |> List.first()

      cond do
        name == "" or present?(node, "disabled") -> []
        tag == "input" and type in @skipped -> []
        true -> [control(node, tag, type, name, labelled, wrapped)]
      end
    end)
  end

  defp control(node, tag, type, name, labelled, wrapped) do
    kind =
      case {tag, type} do
        {"select", _type} -> :select
        {"textarea", _type} -> :textarea
        {_input, "hidden"} -> :hidden
        {_input, "checkbox"} -> :checkbox
        {_input, "radio"} -> :radio
        _text -> :text
      end

    options =
      if kind == :select,
        do: Enum.map(LazyHTML.query(node, "option"), &option/1),
        else: []

    %{
      name: name,
      field: field(name),
      kind: kind,
      type: type,
      value: if(kind == :textarea, do: LazyHTML.text(node), else: attribute(node, "value")),
      checked: present?(node, "checked"),
      required: present?(node, "required"),
      options: options,
      labelled:
        kind == :hidden or MapSet.member?(labelled, attribute(node, "id")) or name in wrapped or
          attribute(node, "aria-label") != ""
    }
  end

  defp option(node) do
    value =
      case LazyHTML.attribute(node, "value") do
        [value] -> value
        [] -> node |> LazyHTML.text() |> String.trim()
      end

    %{value: value, selected: present?(node, "selected")}
  end

  @doc "The attribute a control's name submits: `task[title]` and `title` are `title`."
  def field(name) do
    case Regex.scan(~r/\[([^\]]+)\]/, name) do
      [] -> name |> String.trim_trailing("[]")
      keys -> keys |> List.last() |> List.last()
    end
  end

  @doc """
  The pairs a browser sends for `controls`, after `overrides` (name to a value,
  `:checked` or `:unchecked`): hidden inputs, every text control, a checkbox
  only when checked, the selected option or the first.
  """
  def pairs(controls, overrides \\ %{}) do
    {pairs, _radios} =
      Enum.reduce(controls, {[], MapSet.new()}, fn control, {pairs, radios} ->
        case sent(control, Map.get(overrides, control.name)) do
          nil -> {pairs, radios}
          value when control.kind == :radio -> radio(pairs, radios, control, value)
          value -> {[{control.name, value} | pairs], radios}
        end
      end)

    Enum.reverse(pairs)
  end

  defp radio(pairs, radios, control, value) do
    if MapSet.member?(radios, control.name),
      do: {pairs, radios},
      else: {[{control.name, value} | pairs], MapSet.put(radios, control.name)}
  end

  defp sent(%{kind: :hidden} = control, _override), do: control.value

  defp sent(%{kind: kind} = control, nil) when kind in [:checkbox, :radio],
    do: if(control.checked, do: on(control))

  defp sent(%{kind: :checkbox} = control, :checked), do: on(control)
  defp sent(%{kind: :checkbox}, :unchecked), do: nil

  defp sent(%{kind: :radio} = control, value),
    do: if(on(control) == value, do: value)

  defp sent(%{kind: :select, options: options}, nil) do
    case Enum.find(options, & &1.selected) || List.first(options) do
      nil -> ""
      option -> option.value
    end
  end

  defp sent(control, nil), do: control.value
  defp sent(_control, value) when is_binary(value), do: value

  defp on(%{value: ""}), do: "on"
  defp on(%{value: value}), do: value

  @doc "Pairs as the params a Plug parser makes of them: `task[tags][]` nests and lists."
  def params(pairs) do
    Enum.reduce(pairs, %{}, fn {name, value}, params ->
      [head | keys] = String.split(name, ["[", "]["], trim: false)
      keys = Enum.map(keys, &String.trim_trailing(&1, "]"))
      put([head | keys], value, params)
    end)
  end

  defp put([key, ""], value, params) when is_map(params),
    do: Map.update(params, key, [value], &(List.wrap(&1) ++ [value]))

  defp put([key], value, params) when is_map(params), do: Map.put(params, key, value)

  defp put([key | rest], value, params) when is_map(params) do
    inner = Map.get(params, key, %{})
    Map.put(params, key, put(rest, value, if(is_map(inner), do: inner, else: %{})))
  end

  @doc """
  The submissions a person can make on `controls`, as data. `fill` answers a
  control's sample value, or nil to leave it as rendered; `opts` carries
  `required?`, `limit` and `castable?` over a field, and `foreign` (field to
  an id another visitor owns). Each variant names what it must answer:
  `:saved`, `:refused` or `:either`. Each is filled afresh, so a unique field
  does not refuse the next.
  """
  def variants(controls, fill, opts \\ []) do
    required? = Keyword.get(opts, :required?, fn _field -> false end)
    limit = Keyword.get(opts, :limit, fn _field -> nil end)
    typed? = Keyword.get(opts, :typed?, fn control -> control.type in ~w(number date) end)
    foreign = Keyword.get(opts, :foreign, %{})
    visible = Enum.reject(controls, &(&1.kind == :hidden))

    ([variant("filled", nil, :saved)] ++
       for(%{kind: :checkbox} = c <- visible, do: variant("unchecked", c, :unchecked, :saved)) ++
       Enum.flat_map(visible, &selects/1) ++
       for(
         %{kind: kind} = c when kind in [:text, :textarea, :select] <- visible,
         do: variant("blank", c, "", if(required?.(c.field), do: :refused, else: :either))
       ) ++
       for(
         %{kind: kind} = c when kind in [:text, :textarea] <- visible,
         max = limit.(c.field),
         is_integer(max),
         do: variant("too long", c, String.duplicate("x", max + 1), :either)
       ) ++
       for(
         %{kind: :text} = c <- visible,
         typed?.(c),
         do: variant("uncastable", c, "not-a-#{c.type}", :refused)
       ) ++
       for(
         %{kind: kind} = c when kind in [:text, :select] <- visible,
         id = foreign[c.field],
         do: variant("foreign", c, id, :refused)
       ) ++
       [variant("twice", nil, :either)])
    |> Enum.map(fn variant ->
      Map.put(variant, :overrides, Map.merge(filled(controls, fill), variant.change))
    end)
  end

  defp filled(controls, fill) do
    for control <- controls,
        control.kind != :hidden,
        value = filled_value(control, fill),
        into: %{} do
      {control.name, value}
    end
  end

  defp filled_value(%{kind: :checkbox}, _fill), do: :checked
  defp filled_value(%{kind: :radio}, _fill), do: nil

  defp filled_value(%{kind: :select, options: options}, _fill) do
    case Enum.find(options, & &1.selected) || Enum.find(options, &(&1.value != "")) do
      nil -> nil
      option -> option.value
    end
  end

  defp filled_value(%{value: value} = control, fill),
    do: if(value == "", do: fill.(control), else: fill.(control) || value)

  defp selects(%{kind: :select, options: options} = control) do
    case Enum.reject(options, &(&1.value == "")) do
      [first, _ | _] = chosen ->
        [
          variant("first option", control, first.value, :saved),
          variant("last option", control, List.last(chosen).value, :saved)
        ]

      _one ->
        []
    end
  end

  defp selects(_control), do: []

  defp variant(name, nil, expect), do: %{variant: name, control: nil, change: %{}, expect: expect}

  defp variant(name, control, value, expect),
    do: %{variant: name, control: control.name, change: %{control.name => value}, expect: expect}

  @doc "The error shapes a framework prints, when the page shows one."
  def framework(html) do
    text = html |> LazyHTML.from_document() |> LazyHTML.text()
    Enum.find(@framework, &String.contains?(text, &1))
  end

  @doc "The typed values of `overrides` the refused page no longer holds."
  def lost(html, overrides, except) do
    doc = LazyHTML.from_document(html)
    held = doc |> LazyHTML.query("input, textarea, select") |> Enum.map(&held/1) |> MapSet.new()

    for {name, value} <- overrides,
        name != except,
        is_binary(value),
        String.trim(value) != "",
        not MapSet.member?(held, {name, value}),
        do: name
  end

  defp held(node) do
    value =
      case LazyHTML.tag(node) do
        ["textarea"] -> LazyHTML.text(node)
        ["select"] -> node |> LazyHTML.query("option[selected]") |> attribute("value")
        _input -> attribute(node, "value")
      end

    {attribute(node, "name"), value}
  end

  defp names(nodes), do: nodes |> LazyHTML.attribute("name") |> MapSet.new()

  defp attribute(node, name, default \\ ""),
    do: node |> LazyHTML.attribute(name) |> List.first(default)

  defp present?(node, name), do: LazyHTML.attribute(node, name) != []
end
