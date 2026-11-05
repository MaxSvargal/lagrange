defmodule Gatehouse.Deprecations do
  @moduledoc """
  Deprecations past their removal date (`testing/FR-300`). A `@deprecated`,
  `@doc deprecated:` or `@moduledoc deprecated:` message names its
  replacement and `Removed after YYYY-MM-DD.`; each one past that date, and
  each one with no date, is reported. With `fail_after:` days, one past its
  date by more than that blocks.
  """
  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @paths ["lib/**/*.ex", "{apps,packages}/*/lib/**/*.ex"]
  @date ~r/Removed after (\d{4}-\d{2}-\d{2})/
  @defs [:def, :defmacro, :defdelegate, :defguard]

  @typep deprecation :: %{
           file: String.t(),
           line: pos_integer(),
           subject: String.t(),
           message: String.t(),
           date: Date.t() | nil
         }

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root), do: findings(root, Date.utc_today(), nil)

  @doc false
  @spec findings(Path.t(), Date.t(), non_neg_integer() | nil) :: [Finding.t()]
  def findings(root, today, fail_after) do
    for deprecation <- scan(root), finding = finding(deprecation, today, fail_after), do: finding
  end

  @spec finding(deprecation(), Date.t(), non_neg_integer() | nil) :: Finding.t() | nil
  defp finding(%{date: nil} = d, _today, _fail_after),
    do: %Finding{
      rule: "deprecations",
      file: d.file,
      line: d.line,
      message:
        "#{d.subject} names no removal date; end its message with \"Removed after YYYY-MM-DD.\""
    }

  defp finding(d, today, fail_after) do
    late = Date.diff(today, d.date)

    if late > 0,
      do: %Finding{
        rule: "deprecations",
        file: d.file,
        line: d.line,
        message: "#{d.subject} was due for removal on #{d.date}, #{late} days ago: #{d.message}",
        blocking: fail_after != nil and late > fail_after
      }
  end

  @doc false
  @spec dates(String.t()) :: %{String.t() => Date.t() | nil}
  def dates(source) do
    case Code.string_to_quoted(source, columns: false) do
      {:ok, ast} -> Map.new(walk(ast, []), &{&1.subject, &1.date})
      {:error, _} -> %{}
    end
  end

  defp scan(root) do
    for glob <- @paths,
        path <- Path.wildcard(Path.join(root, glob)),
        source = File.read!(path),
        String.contains?(source, "deprecated"),
        {:ok, ast} <- [Code.string_to_quoted(source, columns: false)],
        found <- walk(ast, []),
        do: Map.put(found, :file, Path.relative_to(path, root))
  end

  defp walk({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, outer) do
    name = outer ++ parts
    statements(statements(body), Enum.join(name, "."), name, nil)
  end

  defp walk({_, _, args}, outer) when is_list(args), do: Enum.flat_map(args, &walk(&1, outer))
  defp walk(list, outer) when is_list(list), do: Enum.flat_map(list, &walk(&1, outer))
  defp walk({left, right}, outer), do: walk(left, outer) ++ walk(right, outer)
  defp walk(_node, _outer), do: []

  defp statements({:__block__, _, body}), do: body
  defp statements(nil), do: []
  defp statements(body) when is_list(body), do: body
  defp statements(body), do: [body]

  defp statements([], _module, _name, _pending), do: []

  defp statements([node | rest], module, name, pending) do
    case classify(node) do
      {:deprecated, message, line} ->
        statements(rest, module, name, {message, line})

      {:moduledoc, message, line} ->
        [deprecation(module, message, line) | statements(rest, module, name, pending)]

      {:def, fun} when pending != nil ->
        {message, line} = pending
        subject = if fun, do: "#{module}.#{fun}", else: module
        [deprecation(subject, message, line) | statements(rest, module, name, nil)]

      {:for, body} ->
        statements(statements(body), module, name, nil) ++
          statements(rest, module, name, pending)

      :module ->
        walk(node, name) ++ statements(rest, module, name, pending)

      _other ->
        statements(rest, module, name, pending)
    end
  end

  defp classify({:@, meta, [{:deprecated, _, [message]}]}),
    do: {:deprecated, text(message), meta[:line]}

  defp classify({:@, meta, [{:doc, _, [opts]}]}) when is_list(opts) do
    if Keyword.keyword?(opts) and Keyword.has_key?(opts, :deprecated),
      do: {:deprecated, text(opts[:deprecated]), meta[:line]}
  end

  defp classify({:@, meta, [{:moduledoc, _, [opts]}]}) when is_list(opts) do
    if Keyword.keyword?(opts) and Keyword.has_key?(opts, :deprecated),
      do: {:moduledoc, text(opts[:deprecated]), meta[:line]}
  end

  defp classify({def, _, [head | _]}) when def in @defs, do: {:def, function(head)}
  defp classify({:for, _, args}) when is_list(args), do: {:for, List.last(args)[:do]}
  defp classify({:defmodule, _, _}), do: :module
  defp classify(_node), do: nil

  defp function({:when, _, [head | _]}), do: function(head)

  defp function({name, _, args}) when is_atom(name) and name != :unquote,
    do: "#{name}/#{length(List.wrap(args))}"

  defp function(_generated), do: nil

  defp text(message) when is_binary(message), do: message

  defp text({:<<>>, _, parts}),
    do: Enum.map_join(parts, fn part -> if is_binary(part), do: part, else: "…" end)

  defp text(_other), do: ""

  defp deprecation(subject, message, line) do
    date =
      with [_, iso] <- Regex.run(@date, message),
           {:ok, date} <- Date.from_iso8601(iso),
           do: date,
           else: (_ -> nil)

    %{subject: subject, message: message, line: line, date: date}
  end
end
