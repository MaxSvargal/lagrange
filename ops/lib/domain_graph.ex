defmodule Ops.DomainGraph do
  @moduledoc """
  The domain reference graph of `apps/axonn/lib/axonn`, measured rather than
  remembered.

  ⚠️ This module is **not compiled into any application**. It lives under
  `ops/lib` and is loaded with `Code.require_file/2` by the two things that
  need it: `ops/scripts/domain_graph.exs`, which prints the matrix, and
  `apps/axonn/test/domain_graph_baseline_test.exs`, which fails when the
  measurement drifts from `ops/baselines/domain_graph.tsv`. Compiling it into
  `axonn` would put a build tool in the release and -- since the measurement
  attributes a file to a domain by its directory -- add a file to the very tree
  it measures.

  `enforce-the-domain-graph` exists because nothing in this repository checked
  which domain may call which, and a graph nobody measures is a graph that only
  grows. SCR-001 of that change establishes that `boundary` cannot be the
  enforcement half here: it rejects every dependency cycle unconditionally and
  the measured graph has eight, and its `use Boundary` macro collides with
  `Spark.Dsl` over the `@opts` module attribute on every `Ash.Domain` module.
  The baseline test is the enforcement half instead. A new cross-domain
  reference fails the build with the edge named; a removed one fails too, and
  is resolved by committing the smaller number, which is the measurable delta a
  later change is graded on.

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

  @layers %{
    "Build" => :l3,
    "Design" => :l3,
    "Studio" => :l3,
    "Release" => :l3,
    "Application" => :l3,
    "Engine" => :l2,
    "ModelAccess" => :l2,
    "ImageGeneration" => :l2,
    "Tracing" => :l2,
    "Proof" => :l3,
    "Accounts" => :l1,
    "Assets" => :l1,
    "Billing" => :l1,
    "Mailer" => :l1,
    "Metering" => :l1,
    "Operators" => :l1,
    "Passkeys" => :l1,
    "Repo" => :l1,
    "Resource" => :l1,
    "Routing" => :l1,
    "Sandbox" => :l1,
    "Scope" => :l1,
    "Storage" => :l1,
    "Tenancy" => :l1,
    "Workers" => :l1,
    "Axonn" => :l1
  }

  @source_root "apps/axonn/lib/axonn"

  @doc """
  The node layer of ADR 0008: `:l1` platform services, `:l2` framework, `:l3`
  products and shell. A directory with no entry fails the graph test.
  """
  def layers, do: @layers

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

  defp directory_nodes do
    root = Path.expand(Path.join("../..", @source_root), __DIR__)

    for entry <- File.ls!(root), File.dir?(Path.join(root, entry)), do: Macro.camelize(entry)
  end

  @doc """
  Measure the graph under `repo_root`, returning `%{{from, to} => count}` with
  self-references excluded and zero-count pairs absent.
  """
  def measure(repo_root) do
    root = Path.join(repo_root, @source_root)
    directories = for entry <- File.ls!(root), File.dir?(Path.join(root, entry)), do: entry
    segments = Map.new(directory_nodes(), &{String.to_atom(&1), &1})

    for path <- Path.wildcard(Path.join(root, "**/*.ex")),
        from = owner(path, root, directories),
        reduce: %{} do
      acc ->
        Enum.reduce(references(path), acc, fn segment, acc ->
          case Map.get(segments, segment) do
            nil -> acc
            ^from -> acc
            to -> Map.update(acc, {from, to}, 1, &(&1 + 1))
          end
        end)
    end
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
  def references(path) do
    {_ast, found} =
      path
      |> File.read!()
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {:__aliases__, _meta, [:Axonn, segment | _rest]} = node, acc when is_atom(segment) ->
          {node, [segment | acc]}

        {{:., _, [{:__aliases__, _, [:Module]}, :concat]}, _, [parts]} = node, acc ->
          {node, concat_segment(parts) ++ acc}

        atom, acc when is_atom(atom) and not is_nil(atom) and not is_boolean(atom) ->
          {atom, elixir_atom_segment(atom) ++ acc}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp concat_segment([{:__aliases__, _, [:Axonn, segment | _]} | _]) when is_atom(segment),
    do: [segment]

  defp concat_segment([{:__aliases__, _, [:Axonn]}, {:__aliases__, _, [segment | _]} | _])
       when is_atom(segment),
       do: [segment]

  defp concat_segment([:Axonn, segment | _]) when is_atom(segment), do: [segment]

  defp concat_segment({:sigil_w, _, [{:<<>>, _, [words]}, _]}) when is_binary(words) do
    case String.split(words) do
      ["Axonn", segment | _] -> [String.to_atom(segment)]
      _ -> []
    end
  end

  defp concat_segment(_), do: []

  defp elixir_atom_segment(atom) do
    case Atom.to_string(atom) do
      "Elixir.Axonn." <> rest ->
        [rest |> String.split(".") |> hd() |> String.to_atom()]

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
    summary = summary(counts)

    header = """
    # The accepted domain reference graph. GENERATED -- do not hand-edit.
    #
    #     mix run --no-start ops/scripts/domain_graph.exs --write-baseline
    #
    # One tab-separated `from`, `to`, `count` line per cross-domain edge, from
    # `#{@source_root}`, counted off the AST. `Ops.DomainGraph` and
    # `apps/axonn/test/domain_graph_baseline_test.exs` are the two readers.
    #
    # A change that moves call sites regenerates this file in its own diff, so
    # a reviewer sees which edges moved. Regenerating it to make a red test
    # green is the failure `enforce-the-domain-graph` exists to catch.
    #
    # #{summary.references} references over #{summary.edges} edges, #{length(summary.mutual)} mutually-referencing pairs.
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
      [from, to, count] = String.split(line, "\t")
      {{from, to}, String.to_integer(count)}
    end)
  end

  @doc """
  Describe how `measured` differs from `baseline`, as a list of report lines.
  Empty means no drift.

  ⚠️ Every line names the edge. A drift report that says only "the number
  changed" sends the reader hunting through twelve nodes for the cell that
  moved, which is the failure this whole mechanism exists to prevent.
  """
  def drift(baseline, measured) do
    appeared =
      for {{from, to}, count} <- Enum.sort(measured), not is_map_key(baseline, {from, to}) do
        "  APPEARED  Axonn.#{from} -> Axonn.#{to}  (#{count} #{plural(count)})"
      end

    vanished =
      for {{from, to}, count} <- Enum.sort(baseline), not is_map_key(measured, {from, to}) do
        "  VANISHED  Axonn.#{from} -> Axonn.#{to}  (was #{count} #{plural(count)})"
      end

    changed =
      for {{from, to}, was} <- Enum.sort(baseline),
          now = Map.get(measured, {from, to}),
          not is_nil(now),
          now != was do
        "  CHANGED   Axonn.#{from} -> Axonn.#{to}  #{was} -> #{now}"
      end

    appeared ++ vanished ++ changed
  end

  defp plural(1), do: "reference"
  defp plural(_), do: "references"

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
