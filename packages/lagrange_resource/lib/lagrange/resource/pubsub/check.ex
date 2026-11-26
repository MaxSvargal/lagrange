defmodule Lagrange.Resource.PubSub.Check do
  @moduledoc """
  Reads source and reports each subscription to a resource's PubSub topic
  made outside a live view or live component (`platform/FR-120`).

  A topic is a resource's when its first literal segment is a prefix an
  `Ash.Notifier.PubSub` section in the source read publishes under, or when
  the call is to a subscribe helper named under `config :lagrange_resource,
  :pubsub_check, helpers: [{module, function}]`. A module is a view when it
  uses `Phoenix.LiveView`, `Phoenix.LiveComponent`, or its web module with
  `:live_view` or `:live_component`.

  `scan_topics/1` and `check_topics/2` report the other half: a topic that
  names no tenant (`platform/FR-340`).
  """
  @moduledoc tier: :internal

  @type finding :: %{
          file: String.t(),
          line: pos_integer(),
          module: String.t(),
          topic: String.t()
        }

  @type topic_finding :: %{
          file: String.t(),
          line: pos_integer(),
          module: String.t(),
          topic: String.t(),
          kind: :publication | :function
        }

  @views [[:Phoenix, :LiveView], [:Phoenix, :LiveComponent]]
  @tenant_names [:tenant_id, :tenant, :scope, :run]
  @tenant_structs [:Run, :Scope, :Tenant]

  @doc """
  The findings in `sources`, a list of `{file, source}`, sorted by file and
  line; the prefixes come from every resource among them and `prefixes:`.
  """
  @spec scan([{String.t(), String.t()}], keyword()) :: [finding()]
  def scan(sources, opts \\ []) do
    parsed = for {file, source} <- sources, {:ok, ast} <- [parse(source, file)], do: {file, ast}
    declared = Enum.flat_map(parsed, fn {_file, ast} -> ast |> modules() |> prefixes() end)
    opts = Keyword.update(opts, :prefixes, declared, &(&1 ++ declared))

    parsed
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.flat_map(fn {file, ast} -> ast_findings(ast, file, rules(opts)) end)
  end

  @doc """
  `:ok` when every finding is in `allowed`, a set of `{file, module}`, and
  every allowed pair is still found; otherwise the lines to report.
  """
  @spec check([finding()], MapSet.t({String.t(), String.t()})) :: :ok | {:error, [String.t()]}
  def check(findings, allowed) do
    new =
      for finding <- findings, not MapSet.member?(allowed, {finding.file, finding.module}) do
        "#{finding.file}:#{finding.line}: #{finding.module} subscribes to `#{finding.topic}` " <>
          "outside a live view"
      end

    found = MapSet.new(findings, &{&1.file, &1.module})

    stale =
      for {file, module} <- Enum.sort(MapSet.difference(allowed, found)) do
        "no longer found, drop the line: #{file}\t#{module}"
      end

    if new == [] and stale == [], do: :ok, else: {:error, new ++ stale}
  end

  @doc """
  The topics in `sources` that name no tenant, sorted by file and line: a
  publication of an isolated resource without the resource's tenant
  attribute, and a `topic` or `*_topic` function with no tenant in its
  arguments (`platform/FR-340`).
  """
  @spec scan_topics([{String.t(), String.t()}]) :: [topic_finding()]
  def scan_topics(sources) do
    for {file, source} <- Enum.sort_by(sources, &elem(&1, 0)),
        {:ok, ast} <- [parse(source, file)],
        {name, body} <- modules(ast),
        finding <- topic_findings(body),
        do: Map.merge(finding, %{file: file, module: name})
  end

  @doc """
  `:ok` when every topic finding is in `allowed`, a set of `{file, module}`,
  and every allowed pair is still found; otherwise the lines to report.
  """
  @spec check_topics([topic_finding()], MapSet.t({String.t(), String.t()})) ::
          :ok | {:error, [String.t()]}
  def check_topics(findings, allowed) do
    new =
      for finding <- findings, not MapSet.member?(allowed, {finding.file, finding.module}) do
        "#{finding.file}:#{finding.line}: #{finding.module} #{topic_message(finding)}"
      end

    found = MapSet.new(findings, &{&1.file, &1.module})

    stale =
      for {file, module} <- Enum.sort(MapSet.difference(allowed, found)) do
        "no longer found, drop the line: #{file}\t#{module}"
      end

    if new == [] and stale == [], do: :ok, else: {:error, new ++ stale}
  end

  defp topic_message(%{kind: :publication, topic: topic}),
    do: "publishes `#{topic}`, which names no tenant"

  defp topic_message(%{kind: :function, topic: topic}),
    do: "defines `#{topic}`, which takes no tenant"

  defp topic_findings(body) do
    case publications(body) do
      nil -> topic_functions(body)
      publications -> unscoped_publications(body, publications)
    end
  end

  defp publications(body) do
    case for({:pub_sub, _meta, [[do: section]]} <- statements(body), do: statements(section)) do
      [] -> nil
      sections -> Enum.concat(sections)
    end
  end

  defp unscoped_publications(body, publications) do
    tenant = tenant_attribute(body)

    prefix =
      Enum.find_value(publications, fn
        {:prefix, _meta, [p]} -> p
        _other -> nil
      end)

    if isolated?(body) do
      for {publish, meta, [_action, parts | _opts]} <- publications,
          publish in [:publish, :publish_all],
          tenant not in List.flatten(List.wrap(parts)) do
        %{
          kind: :publication,
          line: meta[:line],
          topic: Enum.join([prefix, Macro.to_string(parts)], " ")
        }
      end
    else
      []
    end
  end

  defp isolated?(body) do
    not Enum.any?(statements(body), &match?({:isolated?, _meta, [false]}, &1))
  end

  defp tenant_attribute(body) do
    Enum.find_value(statements(body), :tenant_id, fn
      {:tenant_content, _meta, [[do: section]]} ->
        Enum.find_value(statements(section), fn
          {:key, _meta, [key]} when is_atom(key) -> key
          _other -> nil
        end)

      _other ->
        nil
    end)
  end

  defp topic_functions(body) do
    {_ast, found} =
      Macro.prewalk(body, [], fn
        {:def, meta, [head | _rest]} = node, acc ->
          {node, topic_function(head, meta, acc)}

        node, acc ->
          {node, acc}
      end)

    found |> Enum.reverse() |> Enum.uniq_by(& &1.line)
  end

  defp topic_function({:when, _meta, [head | _guard]}, meta, acc),
    do: topic_function(head, meta, acc)

  defp topic_function({name, _call_meta, args}, meta, acc) when is_atom(name) do
    args = if is_list(args), do: args, else: []

    if topic_name?(name) and not Enum.any?(args, &tenant_argument?/1),
      do: [
        %{
          kind: :function,
          line: meta[:line],
          topic: "#{name}(#{Enum.map_join(args, ", ", &Macro.to_string/1)})"
        }
        | acc
      ],
      else: acc
  end

  defp topic_function(_head, _meta, acc), do: acc

  defp topic_name?(name) do
    name = Atom.to_string(name)
    name == "topic" or String.ends_with?(name, "_topic")
  end

  defp tenant_argument?({:\\, _meta, [argument, _default]}), do: tenant_argument?(argument)

  defp tenant_argument?({:=, _meta, [left, right]}),
    do: tenant_argument?(left) or tenant_argument?(right)

  defp tenant_argument?({:%, _meta, [{:__aliases__, _, parts}, _fields]}),
    do: List.last(parts) in @tenant_structs

  defp tenant_argument?({name, _meta, context}) when is_atom(name) and is_atom(context),
    do: name in @tenant_names

  defp tenant_argument?(_argument), do: false

  defp parse(source, file), do: Code.string_to_quoted(source, file: file)

  defp rules(opts) do
    config = Lagrange.Config.get_env(:lagrange_resource, :pubsub_check, [])

    %{
      prefixes: MapSet.new(Keyword.get(opts, :prefixes, [])),
      helpers:
        opts
        |> Keyword.get(:helpers, Keyword.get(config, :helpers, []))
        |> MapSet.new(fn {module, fun} -> {Module.split(module), fun} end)
    }
  end

  defp ast_findings(ast, file, rules) do
    for {name, body} <- modules(ast),
        not view?(body),
        {line, topic} <- subscriptions(body, rules) do
      %{file: file, line: line, module: name, topic: topic}
    end
    |> Enum.uniq()
    |> Enum.sort_by(& &1.line)
  end

  # Each module in `ast` as `{name, body}`, nested ones named in full; a
  # body stops at the modules nested in it.
  defp modules(ast, parent \\ nil) do
    ast
    |> nested()
    |> Enum.flat_map(fn {alias_ast, body} ->
      name = Enum.join(Enum.reject([parent, Macro.to_string(alias_ast)], &is_nil/1), ".")
      [{name, own(body)} | modules(body, name)]
    end)
  end

  defp nested(ast) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {:defmodule, _meta, [name, [do: body]]}, acc -> {nil, [{name, body} | acc]}
        node, acc -> {node, acc}
      end)

    Enum.reverse(found)
  end

  defp own(body) do
    Macro.prewalk(body, fn
      {:defmodule, _meta, _args} -> nil
      node -> node
    end)
  end

  defp statements({:__block__, _meta, statements}), do: statements
  defp statements(statement), do: [statement]

  defp view?(body) do
    aliases = aliases(body)

    Enum.any?(statements(body), fn
      {:use, _meta, [_web, kind]} when kind in [:live_view, :live_component] -> true
      {:use, _meta, [target | _opts]} -> resolve(target, aliases) in @views
      _other -> false
    end)
  end

  defp prefixes(modules) do
    for {_name, body} <- modules,
        {:pub_sub, _meta, [[do: section]]} <- statements(body),
        prefix <- section_prefixes(statements(section)),
        do: prefix
  end

  defp section_prefixes(statements) do
    case for({:prefix, _meta, [prefix]} when is_binary(prefix) <- statements, do: prefix) do
      [] ->
        for {publish, _meta, [_action, topic | _opts]} <- statements,
            publish in [:publish, :publish_all],
            segment = first_segment(topic, %{}),
            segment != nil,
            do: segment

      declared ->
        declared
    end
  end

  defp subscriptions(body, rules) do
    aliases = aliases(body)
    attributes = attributes(body)

    {_ast, found} =
      Macro.prewalk(body, [], fn
        {{:., meta, [target, fun]}, _call_meta, args} = node, acc when is_atom(fun) ->
          {node, subscription(resolve(target, aliases), fun, args, meta, attributes, rules, acc)}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp subscription(
         [:Phoenix, :PubSub],
         :subscribe,
         [_pubsub, topic | _opts],
         meta,
         attributes,
         rules,
         acc
       ) do
    segment = first_segment(topic, attributes)

    if segment && MapSet.member?(rules.prefixes, segment),
      do: [{meta[:line], segment} | acc],
      else: acc
  end

  defp subscription(parts, fun, _args, meta, _attributes, rules, acc) when is_list(parts) do
    names = Enum.map(parts, &Atom.to_string/1)

    if MapSet.member?(rules.helpers, {names, fun}),
      do: [{meta[:line], Enum.join(names, ".") <> ".#{fun}"} | acc],
      else: acc
  end

  defp subscription(_parts, _fun, _args, _meta, _attributes, _rules, acc), do: acc

  defp first_segment(literal, _attributes) when is_binary(literal), do: segment(literal)
  defp first_segment([literal | _rest], _attributes) when is_binary(literal), do: segment(literal)

  defp first_segment({:<>, _meta, [left, _right]}, attributes),
    do: first_segment(left, attributes)

  defp first_segment({:<<>>, _meta, [literal | _rest]}, _attributes) when is_binary(literal),
    do: segment(literal)

  defp first_segment({:@, _meta, [{name, _attr_meta, context}]}, attributes)
       when is_atom(name) and is_atom(context) do
    case Map.fetch(attributes, name) do
      {:ok, value} -> first_segment(value, attributes)
      :error -> nil
    end
  end

  defp first_segment(_topic, _attributes), do: nil

  defp segment(literal) do
    case literal |> String.split(":") |> hd() do
      "" -> nil
      segment -> segment
    end
  end

  defp attributes(body) do
    for {:@, _meta, [{name, _attr_meta, [value]}]} <- statements(body),
        is_atom(name),
        into: %{},
        do: {name, value}
  end

  defp aliases(body) do
    body
    |> statements()
    |> Enum.flat_map(fn
      {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, children}]} ->
        for {:__aliases__, _, parts} <- children, do: {List.last(parts), base ++ parts}

      {:alias, _, [{:__aliases__, _, parts}, [as: {:__aliases__, _, [as]}]]} ->
        [{as, parts}]

      {:alias, _, [{:__aliases__, _, parts}]} ->
        [{List.last(parts), parts}]

      _other ->
        []
    end)
    |> Map.new()
  end

  defp resolve({:__aliases__, _, [first | rest]}, aliases) when is_atom(first) do
    case Map.fetch(aliases, first) do
      {:ok, parts} -> parts ++ rest
      :error -> [first | rest]
    end
  end

  defp resolve(_target, _aliases), do: nil
end
