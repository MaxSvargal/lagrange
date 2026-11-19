defmodule LagrangeGen.Mounts do
  @moduledoc """
  Places each built operation's form on its page when nothing there submits
  it yet, with its entity's rows: a
  per-row form inside the element that renders each row, a create directly
  before the list, and at the end of the page when the page lists none.
  """
  @moduledoc tier: :public

  alias LagrangeGen.Forms
  alias LagrangeApp.Naming

  @toggle ~r/<(form|input)\b[^>]*data-generated="toggle"[^>]*>/
  @void ~w(area base br col embed hr img input link meta source track wbr)

  @doc """
  Each page template that gains a form, keyed by its path, with its forms
  placed, and the operations whose page has no template in `sources`.

  `sources` holds the application's web sources by path.
  """
  @spec placed(%{String.t() => String.t()}, String.t() | module(), [map()]) ::
          {%{String.t() => String.t()}, [map()]}
  def placed(sources, app, operations) do
    web = web(app)
    dir = "lib/#{Macro.underscore(web)}"
    pages = Map.reject(sources, fn {path, _source} -> String.contains?(path, "/forms/") end)

    {mountable, unmounted} =
      operations
      |> Enum.reject(&(LagrangeGen.RecordPages.on_record?(&1) or mounted?(pages, web, &1)))
      |> Enum.split_with(&Map.has_key?(sources, template(dir, &1)))

    placed =
      mountable
      |> Enum.group_by(&template(dir, &1))
      |> Map.new(fn {path, built} ->
        {path, Enum.reduce(built, sources[path], &place(&2, web, &1, listed?(pages, &1)))}
      end)

    {placed, unmounted}
  end

  @doc """
  `template` with `operation`'s form placed by its entity's rows, or
  appended when the template lists none of them. `listed?` says whether
  any page lists them, for a create appended here.
  """
  @spec place(String.t(), module(), map(), boolean()) :: String.t()
  def place(template, web, operation, listed?) do
    case list(template, operation.table) do
      {_var, _row, _close, parent} when operation.kind == :create ->
        insert(template, parent, Forms.call(web, operation, true))

      {var, _row, close, _parent} when close != nil ->
        insert(template, close, Forms.call(web, operation, {:row, var}))

      _none ->
        String.trim_trailing(template) <> "\n\n" <> Forms.call(web, operation, listed?) <> "\n"
    end
  end

  @doc "Whether `template` renders `table`'s rows with `:for`."
  @spec lists?(String.t(), String.t()) :: boolean()
  def lists?(template, table), do: list(template, table) != nil

  @doc "The page template an operation's form belongs in."
  def template(dir, operation),
    do: "#{dir}/controllers/page_html/#{Naming.page_slug(operation.page)}.html.heex"

  @doc """
  Whether a page source already submits `operation` or calls its form. A
  click submits a delete or a toggle; a toggle (`data-generated="toggle"`)
  mounts no other update.
  """
  def mounted?(pages, web, operation) do
    marks = [
      "#{inspect(Forms.module(web, operation))}.form",
      ~s(phx-submit="#{operation.slug}"),
      ~s(action="#{Naming.operation_path(operation.slug)}")
    ]

    Enum.any?(pages, fn {_path, source} ->
      cond do
        Forms.toggle?(operation) or operation.kind == :delete ->
          String.contains?(source, [~s(phx-click="#{operation.slug}") | marks])

        true ->
          String.contains?(String.replace(source, @toggle, ""), marks)
      end
    end)
  end

  defp listed?(pages, operation),
    do: Enum.any?(pages, fn {_path, source} -> source =~ "<- @#{operation.table}" end)

  defp web(app) when is_atom(app), do: app
  defp web(app), do: Naming.names(app).web

  # --- the element that renders the rows -------------------------------------

  defp list(template, table) do
    tags = tags(template)
    each = ~r/:for=\{\s*(\w+)\s*<-\s*@#{table}\s*\}/

    Enum.find_value(Enum.with_index(tags), fn
      {{:open, name, _at, text} = row, index} ->
        case Regex.run(each, text) do
          [_match, var] ->
            {before, [_row | rest]} = Enum.split(tags, index)
            {var, row, closing(rest, name, []), parent(Enum.reverse(before), []) || row}

          nil ->
            nil
        end

      _other ->
        nil
    end)
  end

  defp closing([{:close, name, _at, _text} = tag | _rest], name, []), do: tag

  defp closing([{:open, name, _at, _text} | rest], row, open),
    do: closing(rest, row, [name | open])

  defp closing([{:close, name, _at, _text} | rest], row, open) do
    if name in open,
      do: closing(rest, row, open |> Enum.drop_while(&(&1 != name)) |> tl()),
      else: closing(rest, row, open)
  end

  defp closing([_self | rest], row, open), do: closing(rest, row, open)
  defp closing([], _row, _open), do: nil

  defp parent([{:open, name, _at, _text} = tag | rest], closed) do
    if name in closed,
      do: parent(rest, closed |> Enum.drop_while(&(&1 != name)) |> tl()),
      else: tag
  end

  defp parent([{:close, name, _at, _text} | rest], closed), do: parent(rest, [name | closed])
  defp parent([_self | rest], closed), do: parent(rest, closed)
  defp parent([], _closed), do: nil

  defp insert(template, {_kind, _name, at, _text}, call) do
    <<before::binary-size(^at), rest::binary>> = template
    indent = before |> String.split("\n") |> List.last()
    indent = if String.trim(indent) == "", do: indent, else: ""
    before <> call <> "\n" <> indent <> rest
  end

  # --- HEEx tags -------------------------------------------------------------

  @doc """
  The tags of a HEEx `source` in order, each `{kind, name, at, text}`: `kind`
  is `:open`, `:close` or `:self`, `at` its byte offset. Comments are skipped.
  """
  @spec tags(String.t()) :: [{:open | :close | :self, String.t(), non_neg_integer(), String.t()}]
  def tags(source), do: tags(source, 0, [])

  defp tags(<<"<!--", rest::binary>>, at, acc) do
    case :binary.match(rest, "-->") do
      {index, 3} ->
        skipped = index + 3
        tags(binary_part(rest, skipped, byte_size(rest) - skipped), at + 4 + skipped, acc)

      :nomatch ->
        Enum.reverse(acc)
    end
  end

  defp tags(<<"<", char, _rest::binary>> = source, at, acc)
       when char in ?a..?z or char in ?A..?Z or char in [?/, ?.] do
    case tag_end(source, 1, 0, nil) do
      nil ->
        Enum.reverse(acc)

      length ->
        <<text::binary-size(^length), rest::binary>> = source
        tags(rest, at + length, [tag(text, at) | acc])
    end
  end

  defp tags(<<_char, rest::binary>>, at, acc), do: tags(rest, at + 1, acc)
  defp tags(<<>>, _at, acc), do: Enum.reverse(acc)

  defp tag_end(source, index, _depth, _quote) when index >= byte_size(source), do: nil

  defp tag_end(source, index, depth, quote) do
    case {:binary.at(source, index), depth, quote} do
      {mark, _depth, mark} -> tag_end(source, index + 1, depth, nil)
      {_char, _depth, mark} when mark != nil -> tag_end(source, index + 1, depth, mark)
      {mark, _depth, nil} when mark in [?", ?'] -> tag_end(source, index + 1, depth, mark)
      {?{, depth, nil} -> tag_end(source, index + 1, depth + 1, nil)
      {?}, depth, nil} -> tag_end(source, index + 1, max(depth - 1, 0), nil)
      {?>, 0, nil} -> index + 1
      _other -> tag_end(source, index + 1, depth, quote)
    end
  end

  defp tag(text, at) do
    [_match, name] = Regex.run(~r{\A</?([^\s/>]+)}, text)

    kind =
      cond do
        String.starts_with?(text, "</") -> :close
        String.ends_with?(text, "/>") or String.downcase(name) in @void -> :self
        true -> :open
      end

    {kind, name, at, text}
  end
end
