if !Code.ensure_loaded?(Ops.TestKitPaths), do: Code.require_file("test_kit_paths.ex", __DIR__)
if !Code.ensure_loaded?(Ops.SourceCache), do: Code.require_file("source_cache.ex", __DIR__)

defmodule Ops.DomainGraph do
  @moduledoc """
  The domain reference graph of `apps/axonn/lib/axonn` and the engine and platform packages,
  measured rather than remembered.

  ⚠️ This module is **not compiled into any application**. It lives under
  `ops/lib` and is loaded with `Code.require_file/2` by
  `ops/scripts/domain_graph.exs`, which prints the matrix and, with
  `--check`, is the `domain_graph` precommit step holding the baseline and
  `forbidden/3`. Compiling it into `axonn` would put a build tool in the release and
  -- since the measurement attributes a file to a domain by its directory --
  add a file to the very tree it measures.

  `boundary` cannot enforce the graph: it rejects every dependency cycle
  unconditionally and the measured graph has some, and its `use Boundary`
  macro collides with `Spark.Dsl` over the `@opts` module attribute on every
  `Ash.Domain` module. `check/2` is the enforcement instead
  (`verification/FR-043`): a new edge, or an edge over its baseline count,
  fails with the edge named; an edge under its count passes and names the
  command that lowers the baseline.

  ## Why the AST and not the text

  The first cut stripped heredocs and line comments with regexes, which is what
  the change proposal's original matrix was measured with. MEASURED 2026-09-03:
  that regex pairs heredoc delimiters positionally, so a single heredoc
  containing a nested delimiter -- a fenced code block inside a moduledoc,
  which this codebase writes often -- shifts every subsequent pair in the file
  and leaks prose into the count. It credited `Axonn.ModelAccess` with 9
  outbound references to `Axonn.Engine`, every one of them a module name
  mentioned in a `@doc`. `ModelAccess` in fact calls nothing: it is one of the
  two leaves.

  `Code.string_to_quoted!/1` has no such failure mode. A module name inside a
  string literal is a string literal in the AST and is not an alias node, so
  docs, comments and heredocs fall out by construction rather than by a regex
  that has to be right about delimiter nesting.

  What is counted: every `{:__aliases__, _, [:Axonn, Segment | _]}` node in a
  `.ex` file under `apps/axonn/lib/axonn`, attributed to the domain that owns
  the file's directory, excluding self-references. An `alias Axonn.Design`
  counts -- it is a real compile-time reference. So does a module assembled
  from its name (`Module.concat/1` over a literal `Axonn` list or `~w`, or an
  `:"Elixir.Axonn.<Segment>"` atom): the edge is real at run time.
  """

  @declaration Path.expand("../contexts.exs", __DIR__)
  @external_resource @declaration

  @source_root "apps/axonn/lib/axonn"
  @package_roots [
    "packages/axonn_engine/lib/axonn",
    "packages/axonn_platform/lib/axonn",
    "packages/axonn_model_access/lib/axonn"
  ]

  @doc """
  The node layer of ADR 0008: `:l1` platform services, `:l2` framework, `:l3`
  products and shell. Each context's layer is declared in `ops/contexts.exs`;
  `Application`, the shell's `application.ex`, is not a context and is `:l3`.
  A directory with no entry fails the graph test.
  """
  def layers do
    {declaration, _binding} = Code.eval_file(@declaration)

    declaration
    |> Map.new(fn {name, entry} -> {name, entry[:layer]} end)
    |> Map.put("Application", :l3)
  end

  @doc "The rank of every `:l1` context in `ops/contexts.exs` (`platform/FR-012`)."
  def ranks do
    {declaration, _binding} = Code.eval_file(@declaration)
    for {name, entry} <- declaration, entry[:layer] == :l1, into: %{}, do: {name, entry[:rank]}
  end

  @doc """
  The edges of `counts` between two ranked contexts whose target ranks equal
  to or above the source, as `[{from, to, count}]` sorted.
  """
  def upward(counts, ranks) do
    for {{from, to}, count} <- Enum.sort(counts),
        is_map_key(ranks, from) and is_map_key(ranks, to),
        ranks[from] <= ranks[to],
        do: {from, to, count}
  end

  @platform_contexts ~w(Accounts Billing Hosting Metering Operators Repo Storage Tenancy)

  @doc """
  The edges of `counts` no baseline may admit, each as a line naming the edge and the
  rule: an email domain proven through the platform resolver (`platform/FR-034`), an
  engine that names no product, model access or platform context (`agents/FR-391`,
  `FR-441`, `FR-442`), a platform node that names nothing above it or nothing of
  equal or higher rank (`platform/FR-001`, `FR-012`), and a framework node that names
  no product (`model-access/FR-042`).
  """
  def forbidden(counts, layers \\ layers(), ranks \\ ranks()) do
    named =
      [{"Accounts", "Routing", "pass the lookup in instead"}] ++
        for(p <- ~w(Build Design Studio), do: {"Engine", p, "declare a seam in the pipeline"}) ++
        [{"Engine", "ModelAccess", "call Axonn.Engine.Harness or Axonn.Engine.Models"}] ++
        for(p <- @platform_contexts, do: {"Engine", p, "reach the platform through a port"})

    explicit =
      for {from, to, fix} <- named,
          count = Map.get(counts, {from, to}, 0),
          count > 0,
          do: "#{from} -> #{to} (#{count}): #{fix}"

    by_layer =
      for {{from, to}, count} <- Enum.sort(counts),
          {layers[from], layers[to]} in [{:l1, :l2}, {:l1, :l3}, {:l2, :l3}],
          do: "#{from} -> #{to} (#{count}): a #{layers[from]} node names a #{layers[to]} node"

    by_rank =
      for {from, to, count} <- upward(counts, ranks),
          do: "#{from} -> #{to} (#{count}): a platform context names one of equal or higher rank"

    Enum.uniq(explicit ++ by_layer ++ by_rank)
  end

  @doc """
  The nodes, in the order the matrix prints them: one per directory under
  `#{@source_root}`, `Axonn` for the modules that sit beside the directories,
  and `Application` for `application.ex`.
  """
  def nodes do
    directories = directory_nodes()

    Enum.sort(directories ++ ["Axonn", "Application"])
    |> Enum.uniq()
  end

  @doc "The path this measurement reads, relative to the repository root."
  def source_root, do: @source_root

  @doc "The package trees measured beside `#{@source_root}`; their directories are nodes too."
  def package_roots, do: @package_roots

  defp directory_nodes do
    for source <- [@source_root | @package_roots],
        root = Path.expand(Path.join("../..", source), __DIR__),
        entry <- File.ls!(root),
        File.dir?(Path.join(root, entry)),
        not Ops.TestKitPaths.test_kit?(Path.join(source, entry) <> "/"),
        uniq: true,
        do: Macro.camelize(entry)
  end

  @doc """
  Measure the graph under `repo_root`, returning `%{{from, to} => count}` with
  self-references excluded and zero-count pairs absent.
  """
  def measure(repo_root) do
    segments = Map.new(directory_nodes(), &{String.to_atom(&1), &1})

    for source <- [@source_root | @package_roots],
        root = Path.join(repo_root, source),
        directories = for(entry <- File.ls!(root), File.dir?(Path.join(root, entry)), do: entry),
        path <- Path.wildcard(Path.join(root, "**/*.ex")),
        not Ops.TestKitPaths.test_kit?(path),
        from = owner(path, root, directories) do
      {path, from}
    end
    |> Task.async_stream(fn {path, from} -> {from, references(path)} end, timeout: :infinity)
    |> Enum.reduce(%{}, fn {:ok, {from, references}}, acc ->
      Enum.reduce(references, acc, fn segment, acc ->
        case Map.get(segments, segment) do
          nil -> acc
          ^from -> acc
          to -> Map.update(acc, {from, to}, 1, &(&1 + 1))
        end
      end)
    end)
    |> tap(fn _ -> Ops.SourceCache.save() end)
  end

  defp owner(path, root, directories) do
    relative = Path.relative_to(path, root)

    cond do
      relative == "application.ex" ->
        "Application"

      String.contains?(relative, "/") ->
        relative |> String.split("/") |> hd() |> Macro.camelize()

      Path.rootname(relative) in directories ->
        relative |> Path.rootname() |> Macro.camelize()

      true ->
        "Axonn"
    end
  end

  @doc """
  The segments after `Axonn` of every module reference in `path`: an alias,
  `Module.concat/1` over a literal list or `~w` sigil starting with `Axonn`,
  and an atom `:"Elixir.Axonn.<Segment>..."`.
  """
  def references(path), do: path |> walk() |> Enum.flat_map(&segment/1)

  defp segment({:alias, [:Axonn, segment | _]}), do: [segment]
  defp segment({:multi, [:Axonn, segment | _], _suffixes}), do: [segment]
  defp segment({:concat, [:Axonn, segment | _], _complete?}), do: [segment]
  defp segment({:atom, [:Axonn, segment | _]}), do: [segment]
  defp segment(_), do: []

  @doc """
  Every module name written in `path`, in source order, as tagged name parts:

    * `{:alias, parts}` -- an alias starting with `Axonn`;
    * `{:multi, base, suffixes}` -- `alias Axonn.X.{A, B.C}`;
    * `{:concat, parts, complete?}` -- `Module.concat/1` over a list or `~w`,
      with its literal leading parts and whether every part was literal;
    * `{:atom, parts}` -- an `:"Elixir.Axonn..."` atom;
    * `{:via, parts}` -- `A.B` where `A` is a local alias of an `Axonn` module.

  `references/1` and `Ops.ContextExports.references/1` both read this one walk.
  """
  def walk(path), do: Ops.SourceCache.fetch(__MODULE__, :walk, path, &walk_source/1)

  defp walk_source(source) do
    ast = Code.string_to_quoted!(source)
    aliases = local_aliases(ast)

    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, [:Axonn | _] = base}, :{}]}, _, suffixes}, acc ->
          {nil, [{:multi, base, Enum.flat_map(suffixes, &alias_parts/1)} | acc]}

        {:__aliases__, _meta, [:Axonn, segment | _] = parts} = node, acc when is_atom(segment) ->
          {node, [{:alias, parts} | acc]}

        {:__aliases__, _meta, [head, next | rest]} = node, acc
        when is_atom(head) and is_atom(next) and is_map_key(aliases, head) ->
          {node, [{:via, Map.fetch!(aliases, head) ++ [next | rest]} | acc]}

        {{:., _, [{:__aliases__, _, [:Module]}, :concat]}, _, [parts]} = node, acc ->
          {node, concat_item(parts) ++ acc}

        atom, acc when is_atom(atom) and not is_nil(atom) and not is_boolean(atom) ->
          {atom, elixir_atom_item(atom) ++ acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp alias_parts({:__aliases__, _, parts}) when is_list(parts), do: [parts]
  defp alias_parts(_), do: []

  defp local_aliases(ast) do
    {_ast, aliases} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _, [{:__aliases__, _, [:Axonn | _] = parts}]} = node, acc ->
          {node, Map.put(acc, List.last(parts), parts)}

        {:alias, _, [{:__aliases__, _, [:Axonn | _] = parts}, [as: {:__aliases__, _, [name]}]]} =
            node,
        acc ->
          {node, Map.put(acc, name, parts)}

        {:alias, _, [{{:., _, [{:__aliases__, _, [:Axonn | _] = base}, :{}]}, _, suffixes}]} =
            node,
        acc ->
          {node,
           suffixes
           |> Enum.flat_map(&alias_parts/1)
           |> Enum.reduce(acc, &Map.put(&2, List.last(&1), base ++ &1))}

        node, acc ->
          {node, acc}
      end)

    Map.delete(aliases, :Axonn)
  end

  defp concat_item({:sigil_w, _, [{:<<>>, _, [words]}, _]}) when is_binary(words) do
    case String.split(words) do
      ["Axonn", _ | _] = parts -> [{:concat, Enum.map(parts, &String.to_atom/1), true}]
      _ -> []
    end
  end

  defp concat_item(parts) when is_list(parts) do
    {literal, rest} =
      Enum.split_while(parts, fn
        {:__aliases__, _, names} -> Enum.all?(names, &is_atom/1)
        part -> is_atom(part)
      end)

    names =
      Enum.flat_map(literal, fn
        {:__aliases__, _, names} -> names
        atom -> [atom]
      end)

    case names do
      [:Axonn, segment | _] when is_atom(segment) -> [{:concat, names, rest == []}]
      _ -> []
    end
  end

  defp concat_item(_), do: []

  defp elixir_atom_item(atom) do
    case Atom.to_string(atom) do
      "Elixir.Axonn." <> rest ->
        [{:atom, [:Axonn | rest |> String.split(".") |> Enum.map(&String.to_atom/1)]}]

      _ ->
        []
    end
  end

  @doc "Total references, edge count, and the mutually-referencing pairs."
  def summary(counts) do
    mutual =
      for a <- nodes(),
          b <- nodes(),
          a < b,
          Map.has_key?(counts, {a, b}),
          Map.has_key?(counts, {b, a}),
          do: {a, b}

    %{
      references: counts |> Map.values() |> Enum.sum(),
      edges: map_size(counts),
      mutual: mutual
    }
  end

  @doc """
  The baseline serialization: one tab-separated `from`, `to`, `count` line per
  edge, sorted.

  Sorted and one-edge-per-line so that a drift shows up in `git diff` as the
  edges that changed and nothing else. A matrix would re-flow every row when
  one node is added.
  """
  def to_baseline(counts) do
    header = """
    # The accepted domain reference graph: the most references each edge may
    # carry. One tab-separated `from`, `to`, `count` line per cross-domain
    # edge, from `#{@source_root}`, counted off the AST.
    #
    #     mix run --no-start ops/scripts/domain_graph.exs --write-baseline
    #
    # lowers every count to the measured one and drops vanished edges. It
    # raises nothing without `--allow-raise`, and a raise needs a
    # `Ratchet-Raise: ops/baselines/domain_graph.tsv <from> <to> -- <reason>`
    # commit trailer.
    """

    header <>
      Enum.map_join(Enum.sort(counts), "", fn {{from, to}, count} ->
        "#{from}\t#{to}\t#{count}\n"
      end)
  end

  @doc "Parse `to_baseline/1` output back into a counts map, ignoring `#` lines."
  def from_baseline(text) do
    text
    |> String.split("\n", trim: true)
    |> Enum.reject(&String.starts_with?(&1, "#"))
    |> Map.new(fn line ->
      [from, to, count | _annotation] = String.split(line, "\t")
      {{from, to}, String.to_integer(count)}
    end)
  end

  @doc """
  `measured` against `baseline`, edge by edge, as `{over, under}` report
  lines: `over` names each edge new to the baseline or above its count,
  `under` each edge below its count or gone. Only `over` fails.
  """
  def check(baseline, measured) do
    over =
      for {{from, to}, now} <- Enum.sort(measured),
          {was} = {Map.get(baseline, {from, to})},
          is_nil(was) or now > was do
        edge = "Axonn.#{from} -> Axonn.#{to}"
        if was, do: "  OVER  #{edge}  #{was} -> #{now}", else: "  NEW   #{edge}  (#{now})"
      end

    under =
      for {{from, to}, was} <- Enum.sort(baseline),
          now = Map.get(measured, {from, to}, 0),
          now < was,
          do: "  UNDER Axonn.#{from} -> Axonn.#{to}  #{was} -> #{now}"

    {over, under}
  end

  @doc """
  The `domain_graph` precommit step's result: `{:error, report}` naming
  each edge new or over its count, else `{:ok, report}`, which names the
  command that lowers the baseline when an edge fell.
  """
  def verdict(baseline, measured) do
    command = "mix run --no-start ops/scripts/domain_graph.exs --write-baseline"
    path = "ops/baselines/domain_graph.tsv"

    case check(baseline, measured) do
      {[], []} ->
        {:ok, "domain_graph: within #{path}"}

      {[], under} ->
        {:ok,
         "domain_graph: #{length(under)} edges fell below #{path}; lower it with\n" <>
           "  #{command}\n" <> Enum.join(under, "\n")}

      {over, _under} ->
        {:error,
         """
         domain_graph: references grew past #{path}:
         #{Enum.join(over, "\n")}
         Call through a context the edge already reaches, or record the edge with
         `#{command} --allow-raise` and a
         `Ratchet-Raise: #{path} <from> <to> -- <reason>` commit trailer.
         """}
    end
  end

  @doc """
  The baseline `--write-baseline` writes: each edge at the lower of its
  baseline and measured count, vanished edges dropped, new edges left out.
  """
  def lowered(baseline, measured) do
    for {edge, was} <- baseline,
        now = Map.get(measured, edge, 0),
        now > 0,
        into: %{},
        do: {edge, min(was, now)}
  end

  @doc "The eighty-column matrix, as one string."
  def matrix(counts) do
    width = 4

    header =
      String.pad_leading("", width) <>
        Enum.map_join(nodes(), "", &String.pad_leading(String.slice(&1, 0, 3), width))

    rows =
      Enum.map(nodes(), fn from ->
        String.pad_trailing(String.slice(from, 0, 3), width) <>
          Enum.map_join(nodes(), "", fn to ->
            String.pad_leading(to_string(Map.get(counts, {from, to}, ".")), width)
          end)
      end)

    Enum.join([header | rows], "\n")
  end
end
