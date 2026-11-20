defmodule Gatehouse.OpenSpec.SpecRefs do
  @moduledoc """
  A backticked module name or repository path in a living spec names
  something that exists (`verification/FR-073`). A module resolves when it
  is a run of segments of a module the source directories define, as
  `ScenarioLinks.definitions/3` reads them (the module, a namespace over it,
  or an alias of it), or when it is loaded beside the check from a beam of
  the project, its apps or its dependencies; a beam an app the project no
  longer has left in `_build` resolves nothing. A path resolves when it is
  a tracked file, a directory holding one, or a glob matching one, matched
  against the `git ls-files` set without reading the work tree
  (`gates/FR-029`). Fenced code and `ash-derived` regions are skipped.
  A ref in the `refs:` baseline passes, and a row that resolves, or that no
  living spec or active change's spec names, is stale. With no `refs:` setting the check finds nothing.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.ScenarioLinks

  @inline ~r/`([^`\n]+)`/
  @module ~r/\A%?(?<module>[A-Z]\w*(?:\.[A-Z]\w*)+)(?:\.[a-z_]\w*[?!]?(?:\/\d+)?)?(?:\{\})?\z/
  @path ~r/\A[\w.-]+\/[\w.\/*{},?-]*\z/

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)

    case settings[:refs] do
      nil -> []
      file -> findings(root, settings, file)
    end
  end

  defp findings(root, settings, file) do
    baseline = baseline(root, file)
    refs = refs(root, settings[:root])
    resolver = resolver(root, settings)

    resolved =
      for {ref, _path, _line} <- refs,
          ref not in baseline,
          into: Map.new(baseline, &{&1, resolver.(&1)}),
          uniq: true,
          do: {ref, resolver.(ref)}

    resolves? = &Map.fetch!(resolved, &1)

    stale =
      for {ref, path, line} <- refs,
          ref not in baseline,
          not resolves?.(ref),
          do: %Finding{
            rule: "spec refs",
            file: path,
            line: line,
            message: "`#{ref}` names nothing in the tree"
          }

    named = MapSet.new(refs ++ refs(root, Path.join(settings[:root], "changes/*")), &elem(&1, 0))

    rows =
      for row <- Enum.sort(baseline),
          resolves?.(row) or row not in named,
          do: %Finding{
            rule: "spec refs",
            file: file,
            message:
              "`#{row}` #{if resolves?.(row), do: "now resolves", else: "is named by no spec"}; remove the row"
          }

    stale ++ rows
  end

  @doc "Each checked ref in the living specs under `root`, as `{ref, path, line}`."
  @spec refs(Path.t(), String.t()) :: [{String.t(), String.t(), pos_integer()}]
  def refs(root, dir) do
    for path <- Enum.sort(Path.wildcard(Path.join([root, dir, "specs/**/*.md"]))),
        {ref, n} <- path |> File.read!() |> text_refs(),
        do: {ref, Path.relative_to(path, root), n}
  end

  @doc """
  Each checked ref in `text`, a backticked module name or repository path
  outside fenced code and `ash-derived` regions, as `{ref, line}`.
  """
  @spec text_refs(String.t()) :: [{String.t(), pos_integer()}]
  def text_refs(text) do
    for {line, n} <- prose(text),
        [_, ref] <- Regex.scan(@inline, line),
        ref = String.trim(ref),
        kind(ref) != nil,
        do: {ref, n}
  end

  @doc "The module each module ref of `text` names (`App.Ledger` for `App.Ledger.post/2`), each once."
  @spec modules(String.t()) :: [String.t()]
  def modules(text) do
    for {ref, _line} <- text_refs(text), {:module, module} <- [kind(ref)], uniq: true, do: module
  end

  defp prose(text) do
    text
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.reduce({[], nil}, fn {line, n}, {acc, inside} ->
      trimmed = String.trim_leading(line)

      cond do
        inside == nil and String.starts_with?(trimmed, "```") ->
          {acc, :fence}

        inside == :fence and String.starts_with?(trimmed, "```") ->
          {acc, nil}

        inside == nil and String.starts_with?(trimmed, "<!-- ash-derived:start") ->
          {acc, :derived}

        inside == :derived and String.starts_with?(trimmed, "<!-- ash-derived:end") ->
          {acc, nil}

        inside != nil ->
          {acc, inside}

        true ->
          {[{line, n} | acc], nil}
      end
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  defp kind(ref) do
    cond do
      match = Regex.named_captures(@module, ref) ->
        {:module, match["module"]}

      Regex.match?(@path, ref) and top_dir?(ref) ->
        {:path, String.replace(ref, ~r/(:\d+)+\z/, "")}

      true ->
        nil
    end
  end

  defp top_dir?(ref), do: not String.contains?(ref, "://") and not String.starts_with?(ref, ".")

  @doc "Whether a ref resolves under `root`."
  @spec resolver(Path.t(), keyword()) :: (String.t() -> boolean())
  def resolver(root, settings) do
    cache? = Path.expand(root) == Path.expand(Gatehouse.Config.root())

    modules =
      root
      |> ScenarioLinks.definitions(cache?, settings)
      |> Map.keys()
      |> Enum.flat_map(&namespaces/1)
      |> MapSet.new()

    tracked = tracked(root)
    tops = MapSet.new(tracked, &(&1 |> Path.split() |> hd()))
    apps = project_apps()

    fn ref ->
      case kind(ref) do
        {:module, module} ->
          MapSet.member?(modules, module) or loaded?(module, apps)

        {:path, path} ->
          not MapSet.member?(tops, path |> Path.split() |> hd()) or path?(path, tracked)

        nil ->
          true
      end
    end
  end

  defp namespaces(module) do
    parts = String.split(module, ".")
    count = length(parts)

    for from <- 0..(count - 1), n <- 1..(count - from) do
      parts |> Enum.slice(from, n) |> Enum.join(".")
    end
  end

  defp loaded?(module, apps) do
    module = Module.concat([module])
    Code.ensure_loaded?(module) and project_beam?(:code.which(module), apps)
  end

  defp project_beam?(beam, apps) when is_list(beam) do
    case beam |> List.to_string() |> Path.split() |> Enum.reverse() do
      [_file, "ebin", app, "lib", _env, "_build" | _] -> app in apps
      _ -> true
    end
  end

  defp project_beam?(_beam, _apps), do: true

  defp project_apps do
    project = Mix.Project.config()

    [
      project[:app]
      | Map.keys(Mix.Project.deps_paths()) ++ Map.keys(Mix.Project.apps_paths() || %{})
    ]
    |> MapSet.new(&to_string/1)
  end

  defp path?(path, tracked) do
    path = String.trim_trailing(path, "/")

    if String.contains?(path, ["*", "{", "?"]) do
      regex = Regex.compile!("\\A" <> glob(path, true) <> "\\z")
      Enum.any?(tracked, &Regex.match?(regex, &1))
    else
      MapSet.member?(tracked, path)
    end
  end

  # A glob as `Path.wildcard/1` reads it, as a regex over the tracked
  # paths: a wildcard that starts a segment matches no leading dot.
  defp glob("**/" <> rest, true), do: "(?:(?!\\.)[^/]*/)*" <> glob(rest, true)

  defp glob("**" <> rest, start),
    do: dot(start) <> "[^/]*(?:/(?!\\.)[^/]*)*" <> glob(rest, false)

  defp glob("*" <> rest, start), do: dot(start) <> "[^/]*" <> glob(rest, false)
  defp glob("?" <> rest, start), do: dot(start) <> "[^/]" <> glob(rest, false)
  defp glob("/" <> rest, _start), do: "/" <> glob(rest, true)

  defp glob("{" <> rest, start) do
    {alternatives, rest} = alternatives(rest, 0, "", [])
    "(?:" <> Enum.map_join(alternatives, "|", &glob(&1, start)) <> ")" <> glob(rest, false)
  end

  defp glob(<<char::utf8, rest::binary>>, _start),
    do: Regex.escape(<<char::utf8>>) <> glob(rest, false)

  defp glob("", _start), do: ""

  defp dot(true), do: "(?!\\.)"
  defp dot(false), do: ""

  defp alternatives("}" <> rest, 0, current, acc), do: {Enum.reverse([current | acc]), rest}
  defp alternatives("," <> rest, 0, current, acc), do: alternatives(rest, 0, "", [current | acc])

  defp alternatives("{" <> rest, depth, current, acc),
    do: alternatives(rest, depth + 1, current <> "{", acc)

  defp alternatives("}" <> rest, depth, current, acc),
    do: alternatives(rest, depth - 1, current <> "}", acc)

  defp alternatives(<<char::utf8, rest::binary>>, depth, current, acc),
    do: alternatives(rest, depth, current <> <<char::utf8>>, acc)

  defp alternatives("", _depth, current, acc), do: {Enum.reverse([current | acc]), ""}

  defp tracked(root),
    do: Gatehouse.SourceCache.once({__MODULE__, :tracked, root}, fn _ -> read_tracked(root) end)

  defp read_tracked(root) do
    case System.cmd("git", ["ls-files"], cd: root, stderr_to_stdout: true) do
      {out, 0} ->
        files = String.split(out, "\n", trim: true)
        MapSet.new(files ++ Enum.flat_map(files, &parents/1))

      _ ->
        MapSet.new()
    end
  end

  defp parents(path) do
    path |> Path.dirname() |> Stream.iterate(&Path.dirname/1) |> Enum.take_while(&(&1 != "."))
  end

  defp baseline(root, file) do
    case File.read(Path.join(root, file)) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            line = String.trim(line),
            line != "" and not String.starts_with?(line, "#"),
            into: MapSet.new(),
            do: line

      {:error, _} ->
        MapSet.new()
    end
  end
end
