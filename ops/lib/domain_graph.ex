defmodule Ops.DomainGraph do
  @moduledoc """
  The domain reference graph of `apps/axonn/lib/axonn` and the engine and platform packages,
  measured rather than remembered.

  `mix ops.domain_graph` prints the matrix and, with `--check`, is
  the `domain_graph` precommit step holding the baseline and `forbidden/3`.

  `boundary` runs beside it, not instead (`verification/FR-085`): every L1
  domain is an opt-out boundary and the compiler checks only the project it
  compiles. It has no baseline or ranks, and it reports a cycle as a compile
  warning (three pairs today, all among Build, Design and Studio). `check/2`
  is the enforcement (`verification/FR-043`): a new edge, or an edge over its
  baseline count, fails with the edge named; an edge under its count passes
  and names the command that lowers the baseline.

  ## Why the AST and not the text

  The first cut stripped heredocs and line comments with regexes, which is what
  the change proposal's original matrix was measured with. MEASURED 2026-09-03:
  that regex pairs heredoc delimiters positionally, so a single heredoc
  containing a nested delimiter -- a fenced code block inside a moduledoc,
  which this codebase writes often -- shifts every subsequent pair in the file
  and leaks prose into the count. It credited `Lagrange.ModelAccess` with 9
  outbound references to `Lagrange.Engine`, every one of them a module name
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

  @behaviour Gatehouse.Graph.Source

  @declaration Path.expand("../contexts.exs", __DIR__)
  @external_resource @declaration

  @source_root "apps/axonn/lib/axonn"
  @package_roots [
    "packages/lagrange_engine/lib/lagrange",
    "packages/lagrange_platform/lib/lagrange",
    "packages/lagrange_model_access/lib/lagrange",
    "packages/lagrange_observability/lib/lagrange"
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

  @gatehouse Path.expand("../../.gatehouse.exs", __DIR__)
  @external_resource @gatehouse
  @namespace Gatehouse.Config.section(:graph, Path.dirname(@gatehouse))[:namespace]

  @doc "The `graph: [namespace:]` of `.gatehouse.exs`, the roots every measured module sits under."
  def namespace, do: @namespace

  @platform_contexts ~w(Accounts Billing Hosting Metering Operators Repo Storage Tenancy)

  @doc """
  The edges of `counts` no baseline may admit, each as a line naming the edge and the
  rule: an email domain proven through the platform resolver (`platform/FR-034`), an
  engine that names no product, model access or platform context (`engine/FR-391`,
  `FR-441`, `FR-442`), a platform node that names nothing above it or nothing of
  equal or higher rank (`platform/FR-001`, `FR-012`), and a framework node that names
  no product (`model-access/FR-042`).
  """
  def forbidden(counts, layers \\ layers(), ranks \\ ranks()) do
    named =
      [{"Accounts", "Routing", "pass the lookup in instead"}] ++
        for(p <- ~w(Build Design Studio), do: {"Engine", p, "declare a seam in the pipeline"}) ++
        [{"Engine", "ModelAccess", "call Lagrange.Engine.Harness or Lagrange.Engine.Models"}] ++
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
      for {from, to, count} <- Gatehouse.Graph.Contexts.upward(counts, ranks),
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
        File.dir?(root),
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
        File.dir?(root),
        directories = for(entry <- File.ls!(root), File.dir?(Path.join(root, entry)), do: entry),
        path <- Path.wildcard(Path.join(root, "**/*.ex")),
        not Ops.TestKitPaths.test_kit?(path),
        from = owner(path, root, directories) do
      {path, from}
    end
    |> Gatehouse.Graph.measure(namespace: @namespace, nodes: segments)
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
  def references(path), do: path |> walk() |> Gatehouse.Graph.References.segments(@namespace)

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
  def walk(path), do: Gatehouse.Graph.References.walk(path, @namespace)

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
    #     mix ops.domain_graph --write-baseline
    #
    # lowers every count to the measured one and drops vanished edges. It
    # raises nothing without `--allow-raise`.
    """

    Gatehouse.Graph.Baseline.write(header, counts)
  end

  @doc """
  `measured` against `baseline`, edge by edge, as `{over, under}` report
  lines: `over` names each edge new to the baseline or above its count,
  `under` each edge below its count or gone. Only `over` fails.
  """
  def check(baseline, measured) do
    {over, under} = Gatehouse.Graph.Baseline.compare(baseline, measured)

    {for {from, to, was, now} <- over do
       edge = "#{qualified(from)} -> #{qualified(to)}"
       if was, do: "  OVER  #{edge}  #{was} -> #{now}", else: "  NEW   #{edge}  (#{now})"
     end,
     for(
       {from, to, was, now} <- under,
       do: "  UNDER #{qualified(from)} -> #{qualified(to)}  #{was} -> #{now}"
     )}
  end

  defp qualified(node) do
    product = Path.expand(Path.join(["../..", @source_root, Macro.underscore(node)]), __DIR__)

    if node in ["Axonn", "Application"] or File.dir?(product) or File.regular?(product <> ".ex"),
      do: "Axonn.#{node}",
      else: "Lagrange.#{node}"
  end

  @doc """
  The `domain_graph` precommit step's result: `{:ok, report}`, naming each
  edge new or over its count (reported, never failing) and the command that
  lowers the baseline when an edge fell.
  """
  def verdict(baseline, measured) do
    command = "mix ops.domain_graph --write-baseline"
    path = "ops/baselines/domain_graph.tsv"

    case check(baseline, measured) do
      {[], []} ->
        {:ok, "domain_graph: within #{path}"}

      {[], under} ->
        {:ok,
         "domain_graph: #{length(under)} edges fell below #{path}; lower it with\n" <>
           "  #{command}\n" <> Enum.join(under, "\n")}

      {over, _under} ->
        {:ok,
         """
         domain_graph: references grew past #{path} (reported, not failing):
         #{Enum.join(over, "\n")}
         Call through a context the edge already reaches, or record the edge with
         `#{command} --allow-raise`.
         """}
    end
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

  @impl Gatehouse.Graph.Source
  def edges(root, _graph), do: for({{from, to}, count} <- measure(root), do: {from, to, count})
end
