defmodule Gatehouse.UpstreamPins do
  @moduledoc """
  Dependencies a project overrides away from what its upstream's packages declare (`testing/FR-1194`).
  An `override: true` dependency in the root `mix.exs` or a `mix.exs` two levels down, outside `deps/` and `_build/`, whose `mix.lock` entry another tag,
  ref, branch or version than a `packages/*/mix.exs` of an `openspec: [upstream: ...]` root declares
  fails, unless a comment trailing its line or on its own line directly above names the reason. A
  git declaration with no tag, ref or branch matches nothing. An override that matches every
  declaration is reported as removable, and a file that does not parse is a finding naming it.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.{Config, Finding}

  @git_keys [:tag, :ref, :branch]
  @not_project ~w(deps _build node_modules)

  @impl true
  def findings(root) do
    upstreams =
      for path <- List.wrap(Config.section(:openspec, root)[:upstream]),
          do: Path.expand(path, root)

    {lock, lock_errors} = lock(Path.join(root, "mix.lock"))
    {declared, declared_errors} = declared(upstreams)

    overridden =
      for file <- project_files(root) do
        case overrides(file) do
          {:ok, overrides} ->
            for {app, line, reason?} <- overrides,
                decls = Map.get(declared, app, []),
                decls != [],
                finding = finding(app, Map.get(lock, app), decls, reason?),
                finding,
                do: %{finding | file: Path.relative_to(file, root), line: line}

          {:error, finding} ->
            [%{finding | file: Path.relative_to(file, root)}]
        end
      end

    (Enum.map(lock_errors, &%{&1 | file: "mix.lock"}) ++
       declared_errors ++ List.flatten(overridden))
    |> Enum.map(&%{&1 | rule: "upstream_pins"})
  end

  defp project_files(root) do
    nested =
      for file <- Path.wildcard(Path.join([root, "*", "*", "mix.exs"])),
          hd(Path.split(Path.relative_to(file, root))) not in @not_project,
          do: file

    Enum.filter([Path.join(root, "mix.exs") | nested], &File.regular?/1)
  end

  defp finding(app, locked, decls, reason?) do
    case Enum.reject(decls, fn {_file, want} -> matches?(locked, want) end) do
      [] ->
        %Finding{
          advisory: true,
          message: "#{app} resolves to what the upstream declares; the override can go"
        }

      [{file, want} | _] when not reason? ->
        %Finding{
          message:
            "#{app} is overridden to #{describe(locked)} and #{file} declares #{describe(want)}; " <>
              "follow the upstream or name the reason in a comment above the override"
        }

      _diverging_with_reason ->
        nil
    end
  end

  defp matches?(_locked, {:git, []}), do: false

  defp matches?({:git, _url, sha, opts}, {:git, want}) do
    Enum.all?(want, fn
      {:ref, ref} -> String.starts_with?(sha, ref) or opts[:ref] == ref
      {key, value} -> opts[key] == value
    end)
  end

  defp matches?({:hex, _name, version} = _locked, {:hex, requirement}),
    do: Version.match?(version, requirement)

  defp matches?(_locked, _want), do: false

  defp describe({:git, _url, sha, opts}),
    do: describe({:git, Keyword.take(opts, @git_keys)}) <> " (#{String.slice(sha, 0, 12)})"

  defp describe({:git, []}), do: "the default branch"

  defp describe({:git, want}),
    do: Enum.map_join(want, ", ", fn {key, value} -> "#{key} #{value}" end)

  defp describe({:hex, _name, version}), do: version
  defp describe({:hex, requirement}), do: requirement
  defp describe(nil), do: "nothing in mix.lock"

  defp lock(path) do
    with {:ok, text} <- File.read(path),
         {:ok, quoted} <- quote_lock(text),
         {%{} = lock, _binding} <- Code.eval_quoted(quoted) do
      {Map.new(lock, fn
         {app, {:hex, name, version, _, _, _, _, _}} -> {app, {:hex, name, version}}
         {app, {:hex, name, version, _, _, _, _}} -> {app, {:hex, name, version}}
         {app, {:git, url, sha, opts}} -> {app, {:git, url, sha, opts}}
         {app, other} -> {app, other}
       end), []}
    else
      {:error, :enoent} -> {%{}, []}
      {:error, why} when is_binary(why) -> {%{}, [unparsed(why)]}
      _other -> {%{}, [unparsed("it does not read as a map")]}
    end
  end

  defp quote_lock(text) do
    case Code.with_diagnostics(fn -> Code.string_to_quoted(text) end) do
      {{:ok, quoted}, _quote_warnings} -> {:ok, quoted}
      {{:error, error}, _diagnostics} -> {:error, describe_error(error)}
    end
  end

  defp declared(upstreams) do
    parsed =
      for upstream <- upstreams,
          file <- Path.wildcard(Path.join(upstream, "packages/*/mix.exs")),
          do: {Path.relative_to(file, upstream), parse(File.read!(file))}

    entries =
      for {file, {:ok, deps, _comments}} <- parsed,
          {app, opts, _line} <- deps,
          want = want(opts),
          want,
          do: {app, {file, want}}

    errors = for {file, {:error, why}} <- parsed, do: %{unparsed(why) | file: file}
    {Enum.group_by(entries, &elem(&1, 0), &elem(&1, 1)), errors}
  end

  defp want({:requirement, requirement, _opts}) do
    if match?({:ok, _}, Version.parse_requirement(requirement)), do: {:hex, requirement}
  end

  defp want(opts) when is_list(opts) do
    if Keyword.has_key?(opts, :git) or Keyword.has_key?(opts, :github),
      do: {:git, Keyword.take(opts, @git_keys)}
  end

  defp overrides(file) do
    case parse(File.read!(file)) do
      {:ok, deps, comments} ->
        overrides =
          for {app, opts, line} <- deps,
              options(opts)[:override] == true,
              do: {app, line, Enum.any?(comments, &reason?(&1, line))}

        {:ok, overrides}

      {:error, why} ->
        {:error, unparsed(why)}
    end
  end

  defp reason?(%{line: line}, line), do: true

  defp reason?(%{line: above, previous_eol_count: own_line}, line),
    do: above == line - 1 and own_line > 0

  defp options({:requirement, _requirement, opts}), do: opts
  defp options(opts), do: opts

  defp parse(source) do
    case Code.string_to_quoted_with_comments(source,
           literal_encoder: &{:ok, {:__block__, &2, [&1]}}
         ) do
      {:ok, ast, comments} -> {:ok, deps(ast), comments}
      {:error, error} -> {:error, describe_error(error)}
    end
  end

  defp describe_error({meta, message, token}) when is_list(meta),
    do: "line #{meta[:line]}: #{format_message(message)}#{token}"

  defp describe_error(other), do: inspect(other)

  defp format_message({prefix, suffix}), do: prefix <> suffix
  defp format_message(message), do: to_string(message)

  defp unparsed(why),
    do: %Finding{message: "does not parse (#{why}); upstream pins cannot be checked"}

  defp deps(ast) do
    {_ast, deps} =
      Macro.prewalk(ast, [], fn
        {:__block__, meta, [{key, value}]} = node, acc ->
          {node, dep(plain(key), plain(value), keyword?(key), meta[:line], acc)}

        {:{}, meta, [app, requirement, opts]} = node, acc ->
          {node, dep3(plain(app), plain(requirement), plain(opts), meta[:line], acc)}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(deps)
  end

  defp dep(_app, _value, true, _line, acc), do: acc

  defp dep(app, opts, false, line, acc)
       when is_atom(app) and is_list(opts) and opts != [] do
    if Keyword.keyword?(opts) and dep?(opts), do: [{app, opts, line} | acc], else: acc
  end

  defp dep(app, requirement, false, line, acc) when is_atom(app) and is_binary(requirement),
    do: [{app, {:requirement, requirement, []}, line} | acc]

  defp dep(_app, _value, _keyword?, _line, acc), do: acc

  defp dep3(app, requirement, opts, line, acc)
       when is_atom(app) and is_binary(requirement) and is_list(opts),
       do: [{app, {:requirement, requirement, opts}, line} | acc]

  defp dep3(_app, _requirement, _opts, _line, acc), do: acc

  defp keyword?({:__block__, meta, [_atom]}), do: meta[:format] == :keyword
  defp keyword?(_key), do: false

  defp plain({:__block__, _meta, [value]}), do: plain(value)
  defp plain({key, value}), do: {plain(key), plain(value)}

  defp plain({:{}, _meta, values}) when is_list(values),
    do: values |> Enum.map(&plain/1) |> List.to_tuple()

  defp plain(values) when is_list(values), do: Enum.map(values, &plain/1)
  defp plain(value), do: value

  defp dep?(opts),
    do: Enum.any?([:git, :github, :path, :override, :only, :runtime], &Keyword.has_key?(opts, &1))
end
