defmodule Lagrange.Engine.Prompt.Template do
  @moduledoc """
  The one template language a model's instructions are written in: Liquid,
  through `solid`, with strict variables and filters (`agents/FR-279`).

  A template is parsed once: a shipped one when its module compiles, a
  registry version when it is published. `variables/1` reads the names a
  parsed template uses off its tree, so a variable nobody declared is caught
  before anything renders, never sent as empty text.

  ⚠️ Liquid, never EEx, for anything an operator can write: EEx is code
  execution. Liquid has no code to execute.
  """
  @moduledoc tier: :public

  @typedoc "A parsed template."
  @type t :: Solid.Template.t()

  @render_options [strict_variables: true, strict_filters: true]

  @doc "The tags a template may use: Liquid's own, and `{% task %}`."
  @spec tags() :: %{String.t() => module()}
  def tags, do: Map.put(Solid.Tag.default_tags(), "task", Lagrange.Engine.Prompt.TaskTag)

  @doc """
  Parses `source`, or names what is wrong with it and where.
  """
  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(source) when is_binary(source) do
    case Solid.parse(source, tags: tags()) do
      {:ok, template} -> {:ok, template}
      {:error, error} -> {:error, Exception.message(error)}
    end
  end

  @doc "Parses `source`, raising `ArgumentError` naming `origin` when it does not parse."
  @spec parse!(String.t(), String.t()) :: t()
  def parse!(source, origin) do
    case parse(source) do
      {:ok, template} -> template
      {:error, message} -> raise ArgumentError, "#{origin} does not parse: #{message}"
    end
  end

  @doc """
  The top-level variable names `template` reads, in the order they first
  appear: `{{ objective }}` and `{% if app %}` both count, `{{ a.b }}` is `a`.
  """
  @spec variables(t()) :: [String.t()]
  def variables(%Solid.Template{parsed_template: tree}) do
    tree |> collect([]) |> Enum.reverse() |> Enum.uniq()
  end

  @doc false
  @spec paths(t()) :: [{String.t(), [String.t() | integer() | :dynamic]}]
  def paths(%Solid.Template{parsed_template: tree}) do
    tree |> collect_paths([]) |> Enum.reverse() |> Enum.uniq()
  end

  defp collect_paths(%Solid.Variable{identifier: identifier} = variable, acc)
       when is_binary(identifier) do
    path = [identifier | Enum.map(variable.accesses, &access/1)]
    collect_paths(Map.from_struct(variable), [{variable.original_name, path} | acc])
  end

  defp collect_paths(%_{} = struct, acc), do: collect_paths(Map.from_struct(struct), acc)
  defp collect_paths(map, acc) when is_map(map), do: map |> Map.values() |> collect_paths(acc)
  defp collect_paths(list, acc) when is_list(list), do: Enum.reduce(list, acc, &collect_paths/2)

  defp collect_paths(tuple, acc) when is_tuple(tuple),
    do: tuple |> Tuple.to_list() |> collect_paths(acc)

  defp collect_paths(_leaf, acc), do: acc

  defp access(%Solid.AccessLiteral{value: value}), do: value
  defp access(_variable), do: :dynamic

  defp collect(%Solid.Variable{identifier: identifier} = variable, acc),
    do: collect(Map.from_struct(variable), [identifier | acc])

  defp collect(%_{} = struct, acc), do: collect(Map.from_struct(struct), acc)
  defp collect(map, acc) when is_map(map), do: map |> Map.values() |> collect(acc)
  defp collect(list, acc) when is_list(list), do: Enum.reduce(list, acc, &collect/2)
  defp collect(tuple, acc) when is_tuple(tuple), do: tuple |> Tuple.to_list() |> collect(acc)
  defp collect(_leaf, acc), do: acc

  @doc """
  The variables `template` uses that `declared` does not name, or `[]`. A
  `{% for %}`'s own variable and Liquid's `forloop` are the template's.
  """
  @spec undeclared(t(), [String.t() | atom()]) :: [String.t()]
  def undeclared(template, declared) do
    known =
      MapSet.new(["forloop" | Map.keys(loops(template))] ++ Enum.map(declared, &to_string/1))

    Enum.reject(variables(template), &MapSet.member?(known, &1))
  end

  @doc """
  Each `{% for x in xs %}` in `template` as `%{"x" => "xs"}`: the loop's
  variable and the top-level variable it walks.
  """
  @spec loops(t()) :: %{String.t() => String.t() | nil}
  def loops(%Solid.Template{parsed_template: tree}), do: tree |> fors([]) |> Map.new()

  defp fors(%Solid.Tags.ForTag{variable: variable, enumerable: enumerable} = tag, acc) do
    fors(Map.from_struct(tag), [{variable.identifier, walked(enumerable)} | acc])
  end

  defp fors(%_{} = struct, acc), do: fors(Map.from_struct(struct), acc)
  defp fors(map, acc) when is_map(map), do: map |> Map.values() |> fors(acc)
  defp fors(list, acc) when is_list(list), do: Enum.reduce(list, acc, &fors/2)
  defp fors(tuple, acc) when is_tuple(tuple), do: tuple |> Tuple.to_list() |> fors(acc)
  defp fors(_leaf, acc), do: acc

  defp walked(%Solid.Variable{identifier: name}), do: name
  defp walked(_range), do: nil

  @doc """
  How many times `template` places `slot`: `{% task %}` blocks for `:task`,
  and `{{ slot }}` as an output of its own for any other.
  """
  @spec placements(t(), String.t() | atom()) :: non_neg_integer()
  def placements(%Solid.Template{parsed_template: tree}, slot) do
    name = to_string(slot)

    tree
    |> objects([])
    |> Enum.count(fn
      %Lagrange.Engine.Prompt.TaskTag{} -> name == "task"
      %Solid.Object{argument: %Solid.Variable{identifier: ^name}} -> true
      _other -> false
    end)
  end

  defp objects(%Solid.Object{} = object, acc), do: [object | acc]

  defp objects(%Lagrange.Engine.Prompt.TaskTag{body: body} = tag, acc),
    do: objects(body, [tag | acc])

  defp objects(%_{} = struct, acc), do: objects(Map.from_struct(struct), acc)
  defp objects(map, acc) when is_map(map), do: map |> Map.values() |> objects(acc)
  defp objects(list, acc) when is_list(list), do: Enum.reduce(list, acc, &objects/2)
  defp objects(_leaf, acc), do: acc

  @doc """
  Renders `template` with `assigns`, strictly: a variable the assigns do not
  hold is an error naming it, never empty text.

  `assigns` may be a keyword list or a map, atom or string keyed.
  """
  @spec render(t(), keyword() | map()) :: {:ok, String.t()} | {:error, String.t()}
  def render(%Solid.Template{} = template, assigns) do
    case Solid.render(template, stringify(assigns), @render_options) do
      {:ok, iodata, []} -> {:ok, IO.iodata_to_binary(iodata)}
      {:ok, _iodata, errors} -> {:error, describe(errors)}
      {:error, errors, _partial} -> {:error, describe(errors)}
    end
  end

  @doc "`render/2`, raising `ArgumentError` naming `origin` on an error."
  @spec render!(t(), keyword() | map(), String.t()) :: String.t()
  def render!(template, assigns, origin) do
    case render(template, assigns) do
      {:ok, text} -> text
      {:error, message} -> raise ArgumentError, "#{origin} did not render: #{message}"
    end
  end

  defp stringify(assigns), do: Map.new(assigns, fn {key, value} -> {to_string(key), value} end)

  defp describe(errors), do: errors |> List.wrap() |> Enum.map_join("; ", &message/1)

  defp message(%Solid.UndefinedVariableError{original_name: name}),
    do: "undefined variable `#{name}`"

  defp message(%Solid.UndefinedFilterError{filter: filter}), do: "undefined filter `#{filter}`"
  defp message(%{__exception__: true} = error), do: Exception.message(error)
  defp message(other), do: inspect(other)

  @call_marker ~r/^<!-- prompt: ([a-z_]+) -->\n/m

  @doc """
  A shipped fragment file's texts by call (`Lagrange.Engine.Prompt.Fragment`):
  the whole file as `text`, or each `<!-- prompt: CALL -->` call's. The
  newline that ends the file, or precedes the next marker, is the file's.
  """
  @spec split_calls(String.t()) :: %{String.t() => String.t()}
  def split_calls(source) do
    case Regex.split(@call_marker, source, include_captures: true, trim: true) do
      [_whole] ->
        %{"text" => String.replace_suffix(source, "\n", "")}

      parts ->
        parts
        |> Enum.drop_while(&(not Regex.match?(@call_marker, &1)))
        |> Enum.chunk_every(2)
        |> Map.new(fn
          [marker, text] -> {call_name(marker), String.replace_suffix(text, "\n", "")}
          [marker] -> {call_name(marker), ""}
        end)
    end
  end

  defp call_name(marker), do: @call_marker |> Regex.run(marker) |> List.last()
end
