defmodule LagrangeGen.Bind do
  @moduledoc """
  Binds a form drawn in a template, on request, to an operation
  (`platform/FR-311`). Only the form's opening tag, the names of the inputs it
  matches, the hidden inputs the submission needs and the place its refusal
  shows change; every other byte stays as drawn.
  """
  @moduledoc tier: :public

  alias LagrangeGen.Mounts

  @controls ~w(input select textarea)
  @skipped ~w(submit button reset image)
  @kept ~w(_csrf_token _page)
  @each ~r/:for=\{\s*(\w+)\s*<-\s*@(\w+)\s*\}/

  @type control :: %{
          at: non_neg_integer(),
          text: String.t(),
          tag: String.t(),
          name: String.t() | nil,
          type: String.t(),
          label: String.t() | nil,
          line: pos_integer()
        }
  @type form :: %{
          index: pos_integer(),
          line: pos_integer(),
          at: non_neg_integer(),
          text: String.t(),
          controls: [control()],
          hidden: [String.t()],
          row: {String.t(), String.t()} | nil
        }

  @doc "The forms of `template`, numbered from 1 in document order."
  @spec forms(String.t()) :: [form()]
  def forms(template) do
    tags = Mounts.tags(template)

    tags
    |> Enum.with_index()
    |> Enum.filter(fn {{kind, name, _at, _text}, _index} ->
      kind in [:open, :self] and name in ["form", ".form"]
    end)
    |> Enum.with_index(1)
    |> Enum.map(fn {{{kind, name, at, text}, index}, number} ->
      inner =
        if kind == :open,
          do:
            tags
            |> Enum.drop(index + 1)
            |> Enum.take_while(&(not match?({:close, ^name, _at, _text}, &1))),
          else: []

      {controls, hidden} = controls(template, inner)

      %{
        index: number,
        line: line(template, at),
        at: at,
        text: text,
        controls: controls,
        hidden: hidden,
        row: enclosing_row(Enum.take(tags, index + 1))
      }
    end)
  end

  @spec pick([form()], pos_integer() | nil) :: {:ok, form()} | {:error, String.t()}
  defp pick([form], nil), do: {:ok, form}
  defp pick([], _number), do: {:error, "the template has no form"}

  defp pick(forms, nil),
    do: {:error, "the template has #{length(forms)} forms; pass --form N:\n" <> listing(forms)}

  defp pick(forms, number) do
    case Enum.find(forms, &(&1.index == number)) do
      nil -> {:error, "the template has no form #{number}:\n" <> listing(forms)}
      form -> {:ok, form}
    end
  end

  defp listing(forms),
    do:
      Enum.map_join(
        forms,
        "\n",
        &"  #{&1.index}: line #{&1.line} #{String.slice(&1.text, 0, 80)}"
      )

  @spec match([control()], [String.t()], %{String.t() => String.t()}) ::
          {[{String.t(), control()}], [control()], [String.t()]}
  defp match(controls, fields, types) do
    {pairs, controls, fields} =
      Enum.reduce(
        [
          &(key(&1.name) == &2),
          &(&1.label != nil and words(&1.label) == words(LagrangeGen.humanize(&2)))
        ],
        {[], controls, fields},
        &by(&2, &1)
      )

    {typed, controls, fields} =
      Enum.reduce(fields, {[], controls, []}, fn field, {pairs, left, unmatched} ->
        case Enum.filter(left, &(&1.type != "hidden" and fits?(&1.type, types[field]))) do
          [control] -> {[{field, control} | pairs], List.delete(left, control), unmatched}
          _none_or_several -> {pairs, left, [field | unmatched]}
        end
      end)

    {pairs ++ Enum.reverse(typed), controls, Enum.reverse(fields)}
  end

  defp by({pairs, controls, fields}, same?) do
    Enum.reduce(fields, {pairs, controls, []}, fn field, {pairs, left, unmatched} ->
      case Enum.find(left, &same?.(&1, field)) do
        nil -> {pairs, left, [field | unmatched]}
        control -> {pairs ++ [{field, control}], List.delete(left, control), unmatched}
      end
    end)
    |> then(fn {pairs, left, unmatched} -> {pairs, left, Enum.reverse(unmatched)} end)
  end

  @doc """
  `template` with its form `number` bound to `operation` (`slug`, `kind`,
  `inputs`, optional `types`), submitted the way `base` serves pages. Answers
  the bound template and one notice per input or field left unmatched and per
  target replaced.
  """
  @spec operation(String.t(), map(), :app | :site, pos_integer() | nil) ::
          {:ok, String.t(), [String.t()]} | {:error, String.t()}
  def operation(template, operation, base, number) do
    with {:ok, form} <- pick(forms(template), number) do
      {pairs, left, missing} =
        match(form.controls, operation.inputs, Map.get(operation, :types, %{}))

      {open, replaced} = target(form.text, base, operation.slug)
      {id_pairs, left, hidden, row_notice} = row(form, left, operation)
      pairs = pairs ++ id_pairs

      hidden = site_hidden(base, form) ++ hidden
      indent = indent(template, form.at)

      edits = [
        {form.at, byte_size(form.text),
         errors(template, operation.slug, indent) <> open <> inserted(hidden, indent)}
        | renamed(pairs)
      ]

      notices =
        replaced(replaced, form, operation.slug) ++
          Enum.map(
            left,
            &"line #{&1.line}: the input #{describe(&1)} matches no input of #{operation.slug}; it was left as drawn"
          ) ++
          Enum.map(
            missing,
            &"#{operation.slug}'s input #{&1} has no control in form #{form.index} (line #{form.line}); add one named #{&1}"
          ) ++
          row_notice

      {:ok, apply_edits(template, edits), notices}
    end
  end

  @doc "`edits`, each `{at, length, replacement}` on `template`, applied from the end."
  @spec apply_edits(String.t(), [{non_neg_integer(), non_neg_integer(), String.t()}]) ::
          String.t()
  def apply_edits(template, edits) do
    edits
    |> Enum.sort_by(&elem(&1, 0), :desc)
    |> Enum.reduce(template, fn {at, length, replacement}, template ->
      <<before::binary-size(^at), _old::binary-size(^length), rest::binary>> = template
      before <> replacement <> rest
    end)
  end

  @doc "The renaming edits of `pairs`: each control's `name` set to its field."
  @spec renamed([{String.t(), control()}]) :: [{non_neg_integer(), non_neg_integer(), String.t()}]
  def renamed(pairs) do
    for {field, control} <- pairs, control.name != field do
      {control.at, byte_size(control.text), rename(control, field)}
    end
  end

  defp rename(control, field) do
    pattern = ~r/(\sname\s*=\s*)(?:"[^"]*"|'[^']*'|\{[^}]*\}|[^\s>]+)/

    if Regex.match?(pattern, control.text),
      do: Regex.replace(pattern, control.text, ~s(\\1"#{field}"), global: false),
      else:
        String.replace(control.text, "<" <> control.tag, ~s(<#{control.tag} name="#{field}"),
          global: false
        )
  end

  @spec target(String.t(), :app | :site, String.t()) :: {String.t(), String.t() | nil}
  defp target(text, base, slug) do
    old = Enum.find_value(~w(action phx-submit), &attribute(text, &1))

    stripped =
      Regex.replace(
        ~r/\s(?:action|method|phx-submit)\s*=\s*(?:"[^"]*"|'[^']*'|\{[^}]*\})/,
        text,
        ""
      )

    [_match, tag] = Regex.run(~r/\A<(\.?form)/, stripped)

    submit =
      case base do
        :app -> ~s(phx-submit="#{slug}")
        :site -> ~s(method="post" action="#{LagrangeApp.Naming.operation_path(slug)}")
      end

    new = String.replace(stripped, "<" <> tag, "<#{tag} #{submit}", global: false)
    current = if base == :app, do: slug, else: LagrangeApp.Naming.operation_path(slug)
    {new, if(old not in [nil, current], do: old)}
  end

  defp replaced(nil, _form, _slug), do: []

  defp replaced(old, form, slug),
    do: ["form #{form.index} (line #{form.line}) submitted #{old}; it now submits #{slug}"]

  defp errors(template, slug, indent) do
    if template =~ "errors][:#{slug}]" or template =~ "@errors[:#{slug}]" do
      ""
    else
      ~s|<div data-generated="errors" :if={assigns[:errors][:#{slug}] not in [nil, []]}>| <>
        ~s|<p :for={message <- assigns[:errors][:#{slug}]}>{message}</p></div>\n| <> indent
    end
  end

  defp site_hidden(:app, _form), do: []

  defp site_hidden(:site, form) do
    [
      {"_csrf_token",
       ~s|<input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />|},
      {"_page", ~s(<input type="hidden" name="_page" value={assigns[:page]} />)}
    ]
    |> Enum.reject(fn {name, _input} -> name in form.hidden end)
    |> Enum.map(&elem(&1, 1))
  end

  defp row(_form, left, %{kind: kind}) when kind not in [:update, :delete], do: {[], left, [], []}

  defp row(form, left, operation) do
    case Enum.find(left, &(key(&1.name) == "id")) do
      nil ->
        {hidden, notice} = row_id(form, operation)
        {[], left, hidden, notice}

      control ->
        {[{"id", control}], List.delete(left, control), [], []}
    end
  end

  defp row_id(%{row: {var, _table}}, _operation),
    do: {[~s(<input type="hidden" name="id" value={#{var}.id} />)], []}

  defp row_id(form, operation),
    do:
      {[],
       [
         "form #{form.index} (line #{form.line}) is not inside a row (`:for={row <- @#{LagrangeApp.Naming.table(operation.entity)}}`); " <>
           "add <input type=\"hidden\" name=\"id\" value={row.id} /> for #{operation.slug}"
       ]}

  defp inserted([], _indent), do: ""
  defp inserted(inputs, indent), do: Enum.map_join(inputs, &("\n" <> indent <> "  " <> &1))

  defp describe(control),
    do: "#{control.name || "(unnamed)"}" <> if(control.label, do: " (#{control.label})", else: "")

  # --- reading the drawn form --------------------------------------------------

  defp controls(template, inner) do
    labels = labels(template, inner)

    named =
      for {kind, tag, at, text} <- inner, kind in [:open, :self], tag in @controls do
        type =
          if tag == "input", do: String.downcase(attribute(text, "type") || "text"), else: tag

        name = attribute(text, "name")

        %{
          at: at,
          text: text,
          tag: tag,
          name: if(name && not String.starts_with?(name, "{"), do: name),
          type: type,
          label: label(labels, at, text),
          line: line(template, at)
        }
      end

    {kept, controls} =
      named
      |> Enum.reject(&(&1.tag == "input" and &1.type in @skipped))
      |> Enum.split_with(&(&1.name in @kept))

    {controls, Enum.map(kept, & &1.name)}
  end

  defp labels(template, inner) do
    inner
    |> Enum.with_index()
    |> Enum.flat_map(fn
      {{:open, "label", at, text}, index} ->
        case Enum.find(Enum.drop(inner, index + 1), &match?({:close, "label", _at, _text}, &1)) do
          {:close, _name, close, _text} ->
            start = at + byte_size(text)

            [
              {attribute(text, "for"), at, close,
               words_of(binary_part(template, start, close - start))}
            ]

          nil ->
            []
        end

      _other ->
        []
    end)
  end

  defp label(labels, at, text) do
    id = attribute(text, "id")

    Enum.find_value(labels, fn {for, open, close, words} ->
      if (id != nil and for == id) or (for == nil and at > open and at < close), do: words
    end) || attribute(text, "aria-label")
  end

  defp words_of(html) do
    html
    |> String.replace(~r/<[^>]*>|\{[^}]*\}/, " ")
    |> String.split()
    |> Enum.join(" ")
    |> case do
      "" -> nil
      words -> words
    end
  end

  defp enclosing_row(tags) do
    tags
    |> Enum.reduce([], fn
      {:open, name, _at, text}, stack ->
        [{name, text} | stack]

      {:close, name, _at, _text}, stack ->
        case Enum.split_while(stack, fn {open, _text} -> open != name end) do
          {_inner, [_closed | rest]} -> rest
          {_none, []} -> stack
        end

      {:self, name, _at, text}, stack ->
        if name in ["form", ".form"], do: [{name, text} | stack], else: stack
    end)
    |> Enum.find_value(fn {_name, text} ->
      case Regex.run(@each, text) do
        [_match, var, table] -> {var, table}
        nil -> nil
      end
    end)
  end

  @doc "The value of attribute `key` in the tag `text`, unquoted; an expression keeps its braces."
  @spec attribute(String.t(), String.t()) :: String.t() | nil
  def attribute(text, key) do
    case Regex.run(
           ~r/\s#{Regex.escape(key)}\s*=\s*(?:"([^"]*)"|'([^']*)'|(\{[^}]*\})|([^\s>]+))/,
           text
         ) do
      nil -> nil
      groups -> groups |> tl() |> Enum.find(&(&1 != ""))
    end
  end

  @doc "The attribute a control's `name` submits: `task[title]` and `title` are `title`."
  @spec key(String.t() | nil) :: String.t() | nil
  def key(nil), do: nil

  def key(name) do
    case Regex.scan(~r/\[([^\]]+)\]/, name) do
      [] -> String.trim_trailing(name, "[]")
      keys -> keys |> List.last() |> List.last()
    end
  end

  defp words(text),
    do: text |> String.downcase() |> String.replace(~r/[^\p{L}\p{N}]+/u, " ") |> String.trim()

  defp fits?(_type, nil), do: true
  defp fits?(type, "boolean"), do: type == "checkbox"
  defp fits?(type, field) when field in ~w(integer decimal float), do: type == "number"
  defp fits?(type, "date"), do: type == "date"

  defp fits?(type, field) when field in ~w(datetime utc_datetime naive_datetime),
    do: type == "datetime-local"

  defp fits?(type, _string), do: type not in ~w(checkbox number date datetime-local file radio)

  defp indent(template, at) do
    template
    |> binary_part(0, at)
    |> String.split("\n")
    |> List.last()
    |> then(&Regex.run(~r/\A\s*/, &1))
    |> hd()
  end

  defp line(template, at), do: template |> binary_part(0, at) |> String.split("\n") |> length()
end
