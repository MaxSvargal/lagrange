defmodule LagrangeApp.Wiring do
  @moduledoc """
  What a request cannot reach, read off the application's source and its
  compiled router before the probe runs (`agents/FR-334`): form actions,
  links and `phx-*` events with no route or handler, hand-written POST forms
  without the CSRF token, flash keys nothing writes, HTML `required`
  disagreeing with the resource, and seeds naming fields the resources do not
  have. Prints one JSON object per finding and a last
  `{"wired": files, "not_checked": [...]}` line. A path it cannot resolve is
  not checked, never a finding.
  """
  @moduledoc tier: :public

  @compile {:no_warn_undefined, [Phoenix.Router, Ash.Resource.Info]}

  @seeds "priv/repo/seeds.exs"
  @kept_flash ~w(info error)
  @carried ~w(id _csrf_token _method _page _target)
  @tag ~r/<(\.?[A-Za-z][\w.:-]*)((?:[^>"'{]|"[^"]*"|'[^']*'|\{(?:[^{}]|\{(?:[^{}]|\{[^{}]*\})*\})*\})*)>/s
  @attribute ~r/([A-Za-z_:][\w:.-]*)(?:=("[^"]*"|'[^']*'|\{(?:[^{}]|\{(?:[^{}]|\{[^{}]*\})*\})*\}))?/s

  @doc "The shell command that checks the application from its root."
  def command, do: ~s{mix run --no-start -e "LagrangeApp.Wiring.main()"}

  @doc "Reads the project, checks it and prints the findings."
  def main do
    names = LagrangeApp.Naming.names(to_string(Mix.Project.config()[:app]))
    router = Module.concat(names.web, Router)
    operations = Module.concat(names.web, Operations)

    sources =
      for path <- Path.wildcard("lib/**/*.{ex,heex}"), do: {path, File.read!(path)}

    seeds = if File.regular?(@seeds), do: [{@seeds, File.read!(@seeds)}], else: []

    {findings, not_checked} =
      check(sources,
        routes: routes(router),
        static: static(names.web),
        operations: operations(operations),
        seeds: seeds,
        fields: &fields/1
      )

    Enum.each(findings, &IO.puts(JSON.encode!(&1)))
    IO.puts(JSON.encode!(%{"wired" => length(sources), "not_checked" => not_checked}))
  end

  @doc """
  The findings and the unresolved places for `sources`, `[{path, text}]`.

  Options: `:routes` (`[%{verb: "GET", path: "/tasks/:id"}]`), `:static`
  (path prefixes `Plug.Static` serves), `:operations`
  (`%{slug => %{kind:, inputs:, required:}}`), `:seeds` (`[{path, text}]`)
  and `:fields` (a resource module to its input names, or `nil`).
  """
  def check(sources, opts) do
    routes = Keyword.get(opts, :routes, [])
    handlers = handlers(sources)
    written = written_flash(sources)

    {findings, unresolved} =
      sources
      |> Enum.flat_map(fn {path, text} ->
        text
        |> template(path)
        |> tags()
        |> Enum.flat_map(&tag_findings(&1, path, sources, handlers, routes, opts))
      end)
      |> Enum.split_with(&is_map/1)

    flash =
      Enum.flat_map(sources, fn {path, text} -> flash(path, template(text, path), written) end)

    seeds =
      Enum.flat_map(Keyword.get(opts, :seeds, []), &seed_findings(&1, Keyword.get(opts, :fields)))

    {findings ++ flash ++ seeds, Enum.map(unresolved, fn {:not_checked, place} -> place end)}
  end

  defp template(text, path) do
    if String.ends_with?(path, ".heex"), do: text, else: sigils(text)
  end

  defp sigils(text) do
    text
    |> String.split("\n")
    |> Enum.map_reduce(false, fn line, inside? ->
      cond do
        inside? and String.trim(line) |> String.starts_with?(~s(""")) -> {"", false}
        inside? -> {line, true}
        String.contains?(line, ~s(~H""")) -> {"", true}
        true -> {"", false}
      end
    end)
    |> elem(0)
    |> Enum.join("\n")
  end

  defp tags(text) do
    for [{start, length}, {name_at, name_length}, {attrs_at, attrs_length}] <-
          Regex.scan(@tag, text, return: :index) do
      %{
        name: binary_part(text, name_at, name_length),
        attributes: attributes(binary_part(text, attrs_at, attrs_length)),
        line: line(text, start),
        body: body(text, start + length, binary_part(text, name_at, name_length))
      }
    end
  end

  defp attributes(text) do
    for [_whole, name | value] <- Regex.scan(@attribute, text), into: %{} do
      {name, value(value)}
    end
  end

  defp value([]), do: true
  defp value(["\"" <> _ = quoted]), do: {:literal, String.slice(quoted, 1..-2//1)}
  defp value(["'" <> _ = quoted]), do: {:literal, String.slice(quoted, 1..-2//1)}
  defp value(["{" <> _ = braced]), do: {:expr, braced |> String.slice(1..-2//1) |> String.trim()}

  defp body(text, from, name) when name in ["form", ".form"] do
    rest = binary_part(text, from, byte_size(text) - from)
    close = "</" <> name <> ">"

    case :binary.match(rest, close) do
      {at, _length} -> {from, binary_part(rest, 0, at)}
      :nomatch -> {from, rest}
    end
  end

  defp body(_text, _from, _name), do: nil

  defp line(text, offset), do: 1 + length(:binary.matches(binary_part(text, 0, offset), "\n"))

  defp tag_findings(tag, path, sources, handlers, routes, opts) do
    place = %{"file" => path, "line" => tag.line}

    target(tag, place, routes, opts) ++
      events(tag, place, path, sources, handlers) ++
      csrf(tag, place) ++ required(tag, place, Keyword.get(opts, :operations, %{}))
  end

  defp target(%{name: name, attributes: attributes} = tag, place, routes, opts) do
    for attribute <- ~w(action href navigate patch),
        value = attributes[attribute],
        value != nil,
        result = reached(value, verb(tag, attribute), routes, opts),
        result != :ok do
      case result do
        :not_checked ->
          {:not_checked, Map.put(place, "said", "#{name} #{attribute} is computed")}

        {:not_loaded, module} ->
          {:not_checked,
           Map.put(place, "said", "#{name} #{attribute}: #{inspect(module)} could not be read")}

        {:missing, verb, path} ->
          Map.merge(place, %{
            "check" => "route",
            "path" => path,
            "said" => "#{name} #{attribute} #{verb} #{path} matches no route"
          })

        {:no_operation, slug, path} ->
          Map.merge(place, %{
            "check" => "route",
            "path" => path,
            "said" => "#{name} #{attribute} #{path} names no operation #{slug}"
          })
      end
    end
  end

  defp verb(%{name: name, attributes: attributes}, "action") do
    case attributes["method"] do
      {:literal, method} -> String.upcase(method)
      _none when name == ".form" -> "POST"
      _none -> "GET"
    end
  end

  defp verb(%{attributes: attributes}, "href") do
    case attributes["method"] do
      {:literal, method} -> String.upcase(method)
      _get -> "GET"
    end
  end

  defp verb(_tag, _navigation), do: "GET"

  defp reached(value, verb, routes, opts) do
    operations = Keyword.get(opts, :operations, %{})

    case path(value) do
      :external ->
        :ok

      :computed ->
        :not_checked

      "/actions/" <> slug = path when operations != %{} and verb == "POST" ->
        if Map.has_key?(operations, slug), do: :ok, else: {:no_operation, slug, path}

      path ->
        static = Keyword.get(opts, :static, [])

        cond do
          static?(path, static) or routed?(verb, path, routes) -> :ok
          unloaded = not_loaded(routes) || not_loaded(static) -> {:not_loaded, unloaded}
          true -> {:missing, verb, path}
        end
    end
  end

  defp not_loaded({:not_loaded, module}), do: module
  defp not_loaded(_known), do: nil

  defp path({:literal, value}) do
    cond do
      String.contains?(value, ["<%", "{"]) -> :computed
      String.starts_with?(value, "//") -> :external
      String.starts_with?(value, "/") -> strip(value)
      true -> :external
    end
  end

  defp path({:expr, expr}) do
    case Regex.run(~r/^~p"([^"]*)"$/, expr) do
      [_whole, path] -> path |> String.replace(~r/#\{[^}]*\}/, "_") |> strip()
      nil -> :computed
    end
  end

  defp path(true), do: :external

  defp strip(path), do: path |> String.split(["?", "#"]) |> hd()

  defp static?(_path, {:not_loaded, _web}), do: false

  defp static?(path, static),
    do: Enum.any?(static, &(path == "/" <> &1 or String.starts_with?(path, "/" <> &1 <> "/")))

  defp routed?(_verb, _path, {:not_loaded, _router}), do: false

  defp routed?(verb, path, routes) do
    segments = segments(path)

    Enum.any?(routes, fn route ->
      case String.upcase(to_string(route.verb)) do
        "*" -> Enum.take(segments, length(segments(route.path))) == segments(route.path)
        ^verb -> matches?(segments(route.path), segments)
        _other -> false
      end
    end)
  end

  defp segments(path), do: String.split(path, "/", trim: true)

  defp matches?([], []), do: true
  defp matches?(["*" <> _ | _rest], _path), do: true
  defp matches?([":" <> _ | route], [_any | path]), do: matches?(route, path)
  defp matches?([same | route], [same | path]), do: matches?(route, path)
  defp matches?(_route, _path), do: false

  defp events(%{attributes: attributes}, place, path, sources, handlers) do
    for attribute <- ~w(phx-submit phx-click phx-change),
        {:literal, event} <- [attributes[attribute]],
        event != "",
        not handled?(event, path, sources, handlers) do
      Map.merge(place, %{
        "check" => "event",
        "event" => event,
        "said" => "#{attribute}=\"#{event}\" has no handle_event(\"#{event}\", ...)"
      })
    end
  end

  defp handled?(event, path, sources, handlers) do
    case owner(path, sources) do
      {:live, text} -> catch_all?(text) or event in handled(text)
      :component -> handlers == :any or MapSet.member?(handlers, event)
    end
  end

  defp owner(path, sources) do
    module = if String.ends_with?(path, ".heex"), do: sibling(path), else: path

    case List.keyfind(sources, module, 0) do
      {_path, text} -> if live?(text), do: {:live, text}, else: :component
      nil -> :component
    end
  end

  defp sibling(path),
    do: path |> String.replace(~r/\.html\.heex$|\.heex$/, "") |> Kernel.<>(".ex")

  defp live?(text),
    do:
      Regex.match?(
        ~r/use\s+[\w.]+,\s*:live_(view|component)\b|use\s+Phoenix\.Live(View|Component)\b(?!\.)/,
        text
      )

  defp catch_all?(text), do: Regex.match?(~r/def handle_event\(\s*[a-z_]\w*\s*,/, text)

  defp handlers(sources) do
    if Enum.any?(sources, fn {_path, text} -> catch_all?(text) end),
      do: :any,
      else: sources |> Enum.flat_map(fn {_path, text} -> handled(text) end) |> MapSet.new()
  end

  defp handled(text),
    do: for([_whole, event] <- Regex.scan(~r/def handle_event\(\s*"([^"]+)"/, text), do: event)

  defp csrf(%{name: "form", attributes: attributes, body: {_at, body}}, place) do
    with {:literal, method} <- attributes["method"],
         true <- String.downcase(method) == "post",
         false <- String.contains?(body, ["_csrf_token", "csrf_token", "csrf_input_tag"]) do
      [Map.merge(place, %{"check" => "csrf", "said" => "a POST form without _csrf_token"})]
    else
      _fine -> []
    end
  end

  defp csrf(_tag, _place), do: []

  defp required(%{body: {_at, body}} = tag, place, operations) do
    case operation(tag, operations) do
      nil -> []
      {slug, operation} -> required_findings(slug, operation, controls(body), place, body)
    end
  end

  defp required(_tag, _place, _operations), do: []

  defp operation(%{attributes: attributes}, operations) do
    slug =
      case {attributes["phx-submit"], path(attributes["action"] || true)} do
        {{:literal, event}, _path} -> event
        {_none, "/actions/" <> slug} -> slug
        _neither -> nil
      end

    if slug, do: Enum.find(operations, fn {name, _op} -> to_string(name) == slug end)
  end

  defp controls(body) do
    for %{attributes: attributes} <- tags(body),
        name = control(attributes),
        name != nil,
        name not in @carried do
      {name, Map.has_key?(attributes, "required") and attributes["required"] != {:expr, "false"}}
    end
  end

  defp control(%{"field" => {:expr, expr}}) do
    case Regex.run(~r/\[:(\w+)\]$/, expr) do
      [_whole, name] -> name
      nil -> nil
    end
  end

  defp control(%{"name" => {:literal, name}}) do
    case Regex.run(~r/\[(\w+)\](\[\])?$/, name) do
      [_whole, field | _list] -> field
      nil -> String.trim_trailing(name, "[]")
    end
  end

  defp control(_attributes), do: nil

  defp required_findings(_slug, _operation, [], _place, _body), do: []

  defp required_findings(slug, operation, controls, place, body) do
    marked =
      for {name, true} <- controls,
          name not in operation.required,
          name in operation.inputs,
          do: name

    sent = Enum.map(controls, &elem(&1, 0))

    missing =
      if operation.kind == :create and not String.contains?(body, [":for={", "<%= for"]),
        do: Enum.reject(operation.required, &(&1 in sent)),
        else: []

    Enum.map(marked, fn name ->
      Map.merge(place, %{
        "check" => "required",
        "operation" => to_string(slug),
        "field" => name,
        "said" => "#{name} is marked required, but #{slug} accepts it blank"
      })
    end) ++
      Enum.map(missing, fn name ->
        Map.merge(place, %{
          "check" => "required",
          "operation" => to_string(slug),
          "field" => name,
          "said" => "#{slug} requires #{name}, and this form has no control for it"
        })
      end)
  end

  defp written_flash(sources) do
    for {_path, text} <- sources,
        [_whole, key] <- Regex.scan(~r/put_flash\((?:[^,():"]*,\s*)?[:"](\w+)/, text),
        into: MapSet.new(@kept_flash),
        do: key
  end

  defp flash(path, text, written) do
    for [{at, _length}, {key_at, key_length}] <-
          Regex.scan(~r/(?:@flash\[|Phoenix\.Flash\.get\(@flash,\s*)[:"](\w+)/, text,
            return: :index
          ),
        key = binary_part(text, key_at, key_length),
        not MapSet.member?(written, key) do
      %{
        "check" => "flash",
        "file" => path,
        "line" => line(text, at),
        "key" => key,
        "said" => "reads flash :#{key}, which nothing puts"
      }
    end
  end

  @doc "The findings for one seed file, given a module to its input names (or `nil`)."
  def seed_findings({path, text}, fields) when is_function(fields, 1) do
    case Code.string_to_quoted(text, columns: false) do
      {:ok, ast} ->
        aliases = aliases(ast)

        ast
        |> seeded(aliases)
        |> Enum.flat_map(fn {module, keys} ->
          case fields.(module) do
            nil ->
              []

            known ->
              for {key, line} <- keys, key not in known, do: seed_finding(path, line, module, key)
          end
        end)

      {:error, _unparsed} ->
        []
    end
  end

  def seed_findings(_seeds, _fields), do: []

  defp seed_finding(path, line, module, key) do
    name = module |> Module.split() |> List.last()

    %{
      "check" => "seed",
      "file" => path,
      "line" => line,
      "field" => "#{name}.#{key}",
      "said" => "sets #{key}, which #{name} does not have"
    }
  end

  defp aliases(ast) do
    {_ast, aliases} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _meta, [{:__aliases__, _, parts} | rest]} = node, acc ->
          short =
            case rest do
              [[as: {:__aliases__, _, [as]}]] -> as
              _default -> List.last(parts)
            end

          {node, Map.put(acc, short, parts)}

        node, acc ->
          {node, acc}
      end)

    aliases
  end

  defp seeded(ast, aliases) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {:|>, _meta, [lhs, {_call, _call_meta, args}]} = node, acc when is_list(args) ->
          {node, collect(acc, [lhs | args], aliases)}

        {{:., _meta, _target}, _call_meta, args} = node, acc when is_list(args) ->
          {node, collect(acc, args, aliases)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp collect(acc, args, aliases) do
    modules = for {:__aliases__, _, parts} <- args, do: module(parts, aliases)
    maps = Enum.flat_map(args, &maps/1)

    case modules do
      [module] when maps != [] -> [{module, Enum.flat_map(maps, &keys/1)} | acc]
      _none_or_many -> acc
    end
  end

  defp maps({:%{}, _meta, _pairs} = map), do: [map]
  defp maps(list) when is_list(list), do: Enum.filter(list, &match?({:%{}, _, _}, &1))
  defp maps(_other), do: []

  defp keys({:%{}, meta, pairs}) do
    for {key, _value} <- pairs, is_atom(key), do: {Atom.to_string(key), meta[:line]}
  end

  defp module([head | tail], aliases), do: Module.concat(Map.get(aliases, head, [head]) ++ tail)

  @doc false
  def routes(router) do
    if Code.ensure_loaded?(router),
      do: Enum.map(Phoenix.Router.routes(router), &%{verb: &1.verb, path: &1.path}),
      else: {:not_loaded, router}
  end

  @doc false
  def static(web) do
    cond do
      not Code.ensure_loaded?(web) -> {:not_loaded, web}
      function_exported?(web, :static_paths, 0) -> web.static_paths()
      true -> endpoint_static(Module.concat(web, Endpoint))
    end
  end

  defp endpoint_static(endpoint) do
    with true <- Code.ensure_loaded?(endpoint),
         source when is_list(source) <- endpoint.module_info(:compile)[:source],
         {:ok, text} <- File.read(source) do
      cond do
        not String.contains?(text, "Plug.Static") ->
          []

        words = Regex.run(~r/Plug\.Static,.*?only:\s*~w[(\[{]([^)\]}]*)/s, text) ->
          String.split(List.last(words))

        true ->
          {:not_loaded, endpoint}
      end
    else
      _unreadable -> {:not_loaded, endpoint}
    end
  end

  defp operations(module) do
    if Code.ensure_loaded?(module) and function_exported?(module, :operations, 0) do
      Map.new(module.operations(), fn operation ->
        inputs = if operation.kind == :delete, do: [], else: operation.inputs

        {to_string(operation.slug),
         %{
           kind: operation.kind,
           inputs: Enum.map(inputs, &to_string/1),
           required:
             for(
               input <- inputs,
               LagrangeApp.Probe.required?(operation.entity, input),
               do: to_string(input)
             )
         }}
      end)
    else
      %{}
    end
  end

  defp fields(module) do
    if Code.ensure_loaded?(module) and Ash.Resource.Info.resource?(module) do
      names =
        Enum.map(Ash.Resource.Info.attributes(module), & &1.name) ++
          Enum.map(Ash.Resource.Info.relationships(module), & &1.name) ++
          Enum.flat_map(Ash.Resource.Info.actions(module), fn action ->
            Enum.map(Map.get(action, :arguments, []), & &1.name)
          end)

      Enum.map(names, &to_string/1)
    end
  end
end
