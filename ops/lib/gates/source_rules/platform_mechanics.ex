defmodule Ops.Gates.SourceRules.PlatformMechanics do
  @moduledoc """
  A product test reaches package runtime only through the kit
  (`testing/FR-075`): a drain or enqueue assertion of a package's queue, a
  package worker named in a drain, enqueue assertion or `perform_job`, and a
  package process module passed as a value or called on a function the
  product's own `lib` never calls (its public API is what the product
  calls). The tables are derived from the
  `lib` trees: a module is the package's whose `lib` defines it, and a queue
  both declare belongs to the side that declares it on more workers (a tie
  is the product's). Reaches on a line the diff adds are reported, and each
  app's count against its `test.ceiling` row is reported over it.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [files: 2, rule: 2]

  @tests "apps/*/test/**/*.{ex,exs}"
  @libs ["packages/*/lib/**/*.ex", "apps/*/lib/**/*.ex"]
  @key "platform_mechanics"
  @since "test-the-product-through-the-kit"
  @uses [:GenServer, :Supervisor, :DynamicSupervisor, :Agent, :Registry]
  @job_calls [:perform_job, :all_enqueued, :assert_enqueued, :refute_enqueued]
  @drain_calls [:drain_queue, :drain_jobs]
  @kits %{
    "lagrange_engine" => "Lagrange.Engine.Test.settle/2",
    "lagrange_platform" => "Lagrange.Platform.Test.settle/1"
  }
  @process_instead "a public read or LagrangeTestKit.Events.assert_event/2"

  @permitted %{
    "apps/axonn/test/promoted/let_the_kit_drive_stages/kit_settles_stages_test.exs" =>
      "the stage-cap graders hold the stage runner's slots themselves"
  }

  @type reach :: %{
          line: pos_integer(),
          kind: :queue | :worker | :process,
          name: String.t(),
          package: String.t(),
          instead: String.t()
        }

  def rules do
    memo = make_ref()

    [
      rule(@key, &added_reaches(&1, memo)),
      rule("#{@key}_permitted", &stale(&1, memo)),
      rule("#{@key}_ceiling", &over(&1, memo))
    ]
  end

  @doc "The derived tables of `root`'s `lib` trees: package modules, queues and processes."
  def tables(root) do
    read =
      for rel <- files(root, @libs),
          {:ok, side} <- [side(rel)],
          do:
            {side,
             Gatehouse.SourceCache.fetch(__MODULE__, :lib, Path.join(root, rel), &lib_scan/1)}

    scans = for {side, %{modules: modules}} <- read, m <- modules, do: Map.put(m, :side, side)
    api = for {:product, %{calls: calls}} <- read, call <- calls, into: MapSet.new(), do: call

    defined = MapSet.new(scans, & &1.name)
    package = for %{side: {:package, pkg}} = m <- scans, into: %{}, do: {m.name, pkg}

    workers = for %{side: {:package, pkg}, queue: q} = m <- scans, q != nil, do: {m.name, pkg, q}
    product_workers = for %{side: :product, queue: q} <- scans, q != nil, do: q

    queues =
      for {queue, owners} <- Enum.group_by(workers, &elem(&1, 2), &elem(&1, 1)),
          Enum.count(product_workers, &(&1 == queue)) < length(owners),
          into: %{},
          do: {queue, owners |> Enum.frequencies() |> Enum.max_by(&elem(&1, 1)) |> elem(0)}

    shared =
      for {_m, _pkg, q} <- workers, q in product_workers, uniq: true, do: q

    processes =
      for %{side: {:package, pkg}, process: true} = m <- scans,
          name <- [m.name | registered(m, defined)],
          into: %{},
          do: {name, pkg}

    %{
      modules: package,
      workers: Map.new(workers, fn {name, pkg, _q} -> {name, pkg} end),
      queues: queues,
      shared: Enum.sort(shared),
      processes: processes,
      api: api
    }
  end

  @doc "The reaches into package runtime in `source`, by line."
  @spec reaches(String.t(), map()) :: [reach()]
  def reaches(source, tables) do
    case Code.string_to_quoted(source, columns: false) do
      {:ok, ast} ->
        aliases = aliases(ast)

        {_ast, found} =
          Macro.prewalk(ast, [], fn
            {:alias, _, _}, acc ->
              {:ok, acc}

            {{:., dot, [{:__aliases__, _, _} = module, fun]}, meta, args} = node, acc
            when is_atom(fun) and is_list(args) ->
              found =
                reach(node, aliases, tables) ++ api_reach(module, fun, meta, aliases, tables)

              {{{:., dot, [:receiver, fun]}, meta, args}, found ++ acc}

            node, acc ->
              {node, reach(node, aliases, tables) ++ acc}
          end)

        found |> Enum.uniq_by(&{&1.line, &1.name}) |> Enum.sort_by(&{&1.line, &1.name})

      {:error, _} ->
        []
    end
  end

  @doc "The reaches in each product test file under `root`, `%{file => [reach]}`."
  def scan(root) do
    tables = tables(root)
    digest = :erlang.phash2(tables)

    for rel <- files(root, @tests),
        found = reaches_in(root, rel, tables, digest),
        found != [],
        into: %{},
        do: {rel, found}
  end

  @doc "Lowers each app's `platform_mechanics` row of `test.ceiling` to its count under `root`."
  def lower(root) do
    counts = counts(scan(root))

    for {tree, ceiling} <- held(root),
        count = Map.get(counts, tree, 0),
        count < ceiling do
      path = Path.join([root, tree, "test.ceiling"])

      text =
        Regex.replace(~r/^#{@key}\s+\d+/m, File.read!(path), "#{@key} #{count}", global: false)

      File.write!(path, text)
      Path.join(tree, "test.ceiling")
    end
  end

  @doc "Each app tree's reach count under `root`."
  def counts(scan) do
    scan
    |> Enum.reject(fn {rel, _} -> Map.has_key?(@permitted, rel) end)
    |> Enum.reduce(%{}, fn {rel, found}, acc ->
      Map.update(acc, tree(rel), length(found), &(&1 + length(found)))
    end)
  end

  @doc "The message a reach is reported with."
  def message(%{kind: :queue} = r),
    do: "drains #{r.name}, a queue of #{r.package}'s workers; use #{r.instead}"

  def message(%{kind: :worker} = r),
    do: "names #{r.name}, a worker of #{r.package}; use #{r.instead}"

  def message(%{kind: :process} = r),
    do: "names #{r.name}, a process of #{r.package}; use #{r.instead}"

  defp reaches_in(root, rel, tables, digest) do
    Gatehouse.SourceCache.fetch(__MODULE__, {:reaches, digest}, Path.join(root, rel), fn source ->
      reaches(source, tables)
    end)
  end

  defp scanned(root, memo) do
    key = {__MODULE__, memo, root}

    case Process.get(key) do
      nil ->
        scan = scan(root)
        Process.put(key, scan)
        scan

      scan ->
        scan
    end
  end

  defp added_reaches(root, memo) do
    added = added(root)

    for {rel, found} <- Enum.sort(scanned(root, memo)),
        not Map.has_key?(@permitted, rel),
        r <- found,
        added?(added, rel, r.line),
        do: %{file: rel, line: r.line, report: true, message: message(r)}
  end

  defp stale(root, memo) do
    found = scanned(root, memo)

    for {rel, reason} <- Enum.sort(@permitted),
        not Map.has_key?(found, rel),
        do: %{
          file: rel,
          line: nil,
          message: "permitted (#{reason}), but no longer reaches; drop it"
        }
  end

  defp over(root, memo) do
    counts = counts(scanned(root, memo))
    held = Map.new(held(root))

    for {tree, count} <- Enum.sort(counts),
        ceiling = Map.get(held, tree, 0),
        count > ceiling,
        do: %{
          file: Path.join(tree, "test.ceiling"),
          line: nil,
          report: true,
          message: "#{@key} #{count} > #{ceiling}; a new reach raises it, `mix fix` lowers it"
        }
  end

  defp held(root) do
    for path <- Path.wildcard(Path.join(root, "apps/*/test.ceiling")),
        [_, n] <- [Regex.run(~r/^#{@key}\s+(\d+)/m, File.read!(path))],
        do: {path |> Path.dirname() |> Path.relative_to(root), String.to_integer(n)}
  end

  defp tree(rel), do: rel |> Path.split() |> Enum.take(2) |> Path.join()

  @doc "The row a ceiling file holds for this rule at `count`."
  def ceiling_row(count), do: "#{@key} #{count} # change: #{@since}"

  defp side(rel) do
    case Path.split(rel) do
      ["packages", pkg, "lib" | _] -> {:ok, {:package, pkg}}
      ["apps", _app, "lib" | _] -> {:ok, :product}
      _ -> :error
    end
  end

  # -- lib modules ---------------------------------------------------------

  defp lib_scan(source) do
    case Code.string_to_quoted(source, columns: false) do
      {:ok, ast} -> %{modules: defmodules(ast, []), calls: calls(ast)}
      {:error, _} -> %{modules: [], calls: []}
    end
  end

  defp calls(ast) do
    aliases = aliases(ast)

    {_, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, _} = module, fun]}, _, args} = node, acc
        when is_atom(fun) and is_list(args) ->
          case expand(module, aliases) do
            nil -> {node, acc}
            name -> {node, ["#{name}.#{fun}" | acc]}
          end

        node, acc ->
          {node, acc}
      end)

    Enum.uniq(found)
  end

  defp defmodules({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, prefix)
       when is_list(parts) do
    if Enum.all?(parts, &is_atom/1) do
      full = prefix ++ parts
      statements = block(body)

      [
        %{
          name: name(full),
          queue: Enum.find_value(statements, &queue/1),
          process: process?(statements),
          aliases: aliases_named(body)
        }
        | Enum.flat_map(statements, &defmodules(&1, full))
      ]
    else
      []
    end
  end

  defp defmodules({_, _, args}, prefix) when is_list(args),
    do: Enum.flat_map(args, &defmodules(&1, prefix))

  defp defmodules(list, prefix) when is_list(list),
    do: Enum.flat_map(list, &defmodules(&1, prefix))

  defp defmodules({left, right}, prefix),
    do: defmodules(left, prefix) ++ defmodules(right, prefix)

  defp defmodules(_leaf, _prefix), do: []

  defp block({:__block__, _, statements}), do: statements
  defp block(statement), do: [statement]

  defp queue({:use, _, [{:__aliases__, _, parts}, opts]}) when is_list(opts) do
    if worker?(parts) and is_atom(opts[:queue]), do: inspect(opts[:queue])
  end

  defp queue(_statement), do: nil

  defp worker?(parts), do: parts |> List.last() |> Atom.to_string() |> String.ends_with?("Worker")

  defp process?(statements) do
    Enum.any?(statements, fn
      {:use, _, [{:__aliases__, _, [use]} | _]} when use in @uses -> true
      {:use, _, [{:__aliases__, _, [:Task, :Supervisor]} | _]} -> true
      other -> start_link?(other)
    end)
  end

  defp start_link?(ast) do
    {_, found} =
      Macro.prewalk(ast, false, fn
        :start_link = node, _acc -> {node, true}
        {{:., _, [_, :start_link]}, _, _} = node, _acc -> {node, true}
        node, acc -> {node, acc}
      end)

    found
  end

  defp aliases_named(body) do
    {_, found} =
      Macro.prewalk(body, [], fn
        {:defmodule, _, _}, acc ->
          {:ok, acc}

        {:__aliases__, _, parts} = node, acc when is_list(parts) ->
          if Enum.all?(parts, &is_atom/1), do: {node, [name(parts) | acc]}, else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.uniq(found)
  end

  defp registered(%{name: name, aliases: aliases}, defined) do
    prefix = name |> String.split(".") |> Enum.take(2)

    for alias <- aliases,
        not MapSet.member?(defined, alias),
        Enum.take(String.split(alias, "."), 2) == prefix,
        length(String.split(alias, ".")) > 2,
        do: alias
  end

  # -- test reaches --------------------------------------------------------

  defp aliases(ast) do
    {_, found} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, suffixes} | _]} = node, acc ->
          acc =
            Enum.reduce(suffixes, acc, fn
              {:__aliases__, _, parts}, acc -> Map.put(acc, List.last(parts), base ++ parts)
              _, acc -> acc
            end)

          {node, acc}

        {:alias, _, [{:__aliases__, _, parts} | rest]} = node, acc when is_list(parts) ->
          as =
            case rest do
              [opts] when is_list(opts) ->
                case Keyword.get(opts, :as) do
                  {:__aliases__, _, [as]} -> as
                  _ -> List.last(parts)
                end

              _ ->
                List.last(parts)
            end

          {node, Map.put(acc, as, parts)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp expand({:__aliases__, _, [head | rest] = parts}, aliases) when is_atom(head) do
    full = Map.get(aliases, head, [head]) ++ rest
    if Enum.all?(parts ++ full, &is_atom/1), do: name(full)
  end

  defp expand(_other, _aliases), do: nil

  defp name(parts), do: Enum.map_join(parts, ".", &Atom.to_string/1)

  defp reach({{:., meta, [module, fun]}, _, args}, aliases, tables)
       when fun in @drain_calls and is_list(args) do
    if expand(module, aliases) in ["Oban", "Oban.Testing"],
      do: queue_reaches(args, meta, tables),
      else: []
  end

  defp reach({fun, meta, args}, _aliases, tables)
       when fun in @drain_calls and is_list(args),
       do: queue_reaches(args, meta, tables)

  defp reach({{:., meta, [_module, fun]}, _, args}, aliases, tables)
       when fun in @job_calls and is_list(args),
       do: job_reaches(args, meta, aliases, tables)

  defp reach({fun, meta, args}, aliases, tables) when fun in @job_calls and is_list(args),
    do: job_reaches(args, meta, aliases, tables)

  defp reach({:__aliases__, meta, _} = node, aliases, tables) do
    name = expand(node, aliases)

    case Map.fetch(tables.processes, name) do
      {:ok, pkg} -> [hit(meta, :process, name, pkg, @process_instead)]
      :error -> []
    end
  end

  defp reach(_node, _aliases, _tables), do: []

  defp api_reach(module, fun, meta, aliases, tables) do
    name = expand(module, aliases)

    with {:ok, pkg} <- Map.fetch(tables.processes, name),
         false <- MapSet.member?(tables.api, "#{name}.#{fun}") do
      [hit(meta, :process, "#{name}.#{fun}", pkg, @process_instead)]
    else
      _ -> []
    end
  end

  defp queue_reaches(args, meta, tables) do
    for opts <- args,
        Keyword.keyword?(opts),
        queue = opts[:queue],
        is_atom(queue),
        {:ok, pkg} <- [Map.fetch(tables.queues, inspect(queue))],
        do: hit(meta, :queue, inspect(queue), pkg, kit(pkg))
  end

  defp job_reaches(args, meta, aliases, tables) do
    named =
      Enum.flat_map(args, fn
        {:__aliases__, _, _} = node ->
          [expand(node, aliases)]

        opts when is_list(opts) ->
          if Keyword.keyword?(opts), do: worker_opt(opts, aliases), else: []

        _ ->
          []
      end)

    workers =
      for name <- named,
          {:ok, pkg} <- [Map.fetch(tables.workers, name)],
          do: hit(meta, :worker, name, pkg, kit(pkg))

    workers ++ queue_reaches(args, meta, tables)
  end

  defp worker_opt(opts, aliases) do
    case opts[:worker] do
      {:__aliases__, _, _} = node -> [expand(node, aliases)]
      _ -> []
    end
  end

  defp kit(pkg), do: Map.get(@kits, pkg, "#{pkg}'s public API")

  defp hit(meta, kind, name, pkg, instead),
    do: %{line: meta[:line] || 1, kind: kind, name: name, package: pkg, instead: instead}

  # -- the diff --------------------------------------------------------------

  defp added?(:all, _rel, _line), do: true

  defp added?(added, rel, line) do
    case Map.get(added, rel) do
      nil -> false
      :all -> true
      lines -> MapSet.member?(lines, line)
    end
  end

  defp added(root) do
    with {"\n", 0} <- git(root, ["rev-parse", "--show-prefix"]),
         {diff, 0} <- git(root, ["diff", "--unified=0", "--no-color", "--no-ext-diff", "HEAD"]),
         {untracked, 0} <- git(root, ["ls-files", "--others", "--exclude-standard"]) do
      untracked
      |> String.split("\n", trim: true)
      |> Map.new(&{&1, :all})
      |> Map.merge(LagrangeGen.TestHygiene.added_lines(diff))
    else
      _ -> :all
    end
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)
end
