if Mix.env() == :test do
  defmodule Lagrange.Examples.Matrix do
    @moduledoc """
    The access matrix (`verification/FR-1234`, `verification/FR-1239`):
    `use Lagrange.Examples.Matrix, domain: D` derives, for every create,
    update, destroy and read action of `D`'s resources, one cell per actor
    kind and tenant state the product module names. `Ash.can?` decides each
    cell, and a real call with the action's base input must agree with it:
    allowed is a call that succeeds, refused is a forbidden error and rows
    read before and after that show none written.

    The decisions are pinned in a committed file, `file:` (default
    `test/access.matrix`), one tab-separated row per cell:
    `Resource.action  kind  state  allow|refuse`. A cell missing from the
    file or differing from its row fails. `mix lagrange.examples.write`
    writes the file; it refuses a row that turns from `refuse` to `allow`
    unless given `--change <id>`, which ends the row in `# change: <id>`.
    `expected:` (a function of resource, action, kind and state returning
    `:allow` or `:refuse`) replaces the file. `written:` maps a cell
    `{resource, action, kind, state}` to `{companion, example}`, whose
    written example runs instead of the derived cell.

    A real call also varies the row's declared state (`:base` and each
    `state` of `Lagrange.Resource.Verification`) and the input (`:base`, and
    `:required`, the optional fields left out). Under the `:precommit` gate
    (`Lagrange.Examples.Gate`) the calls of an action are a covering array of
    the pairs of kind, tenant state, row state and input class
    (`verification/FR-1242`); an action only one of which varies makes one
    call per decision, and only touched resources run. Otherwise every
    combination makes its call, and a call must also agree with the pinned
    decision of its cell. Each check and call is a telemetry event,
    `[:lagrange, :examples, :matrix, :can]` and `[..., :call]`. `product:`,
    `resources:`, `skip:` (a list of `{resource, action}`), `gate:` and
    `touched:` are as for the domain suite.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Gate, Generated, Given, Info, Pairs, Product, Runner}
    alias Lagrange.Resource.Verification

    @types [:create, :update, :destroy, :read]
    @header "# Resource.action\tactor kind\ttenant state\tallow|refuse (verification/FR-1234)"

    @type cell :: {module(), atom(), atom(), atom()}
    @type call :: {cell(), row_state :: atom(), input_class :: :base | :required}

    defmacro __using__(opts) do
      domain = Macro.expand(Keyword.fetch!(opts, :domain), __CALLER__)
      only = opts[:resources] && Enum.map(opts[:resources], &Macro.expand(&1, __CALLER__))
      opts = Keyword.drop(opts, [:domain, :resources])

      tests =
        for resource <- Ash.Domain.Info.resources(domain), is_nil(only) or resource in only do
          key = Info.key(resource) <> "/matrix"

          quote do
            @tag subject: unquote(key)
            @tag derived: unquote(inspect(resource))
            test unquote(key) do
              Lagrange.Examples.Matrix.assert!(unquote(resource), unquote(opts))
            end
          end
        end

      quote do
        (unquote_splicing(tests))
      end
    end

    @doc "Checks `resource`'s cells; raises naming every failing cell."
    @spec assert!(module(), keyword()) :: :ok | {:skipped, String.t()}
    def assert!(resource, opts) do
      case check(resource, opts) do
        {:ok, _report} ->
          :ok

        {:skipped, reason} ->
          IO.puts("#{Info.key(resource)}/matrix: skipped, #{reason}")
          {:skipped, reason}

        {:error, failures} ->
          raise ExUnit.AssertionError,
            message:
              "#{Info.key(resource)}/matrix:\n" <> Enum.map_join(failures, "\n", &("  " <> &1))
      end
    end

    @doc """
    `{:ok, report}` with each cell's decision, `{:skipped, why}` for an
    untouched resource under precommit, or `{:error, failures}`.
    """
    @spec check(module(), keyword()) ::
            {:ok, %{cell() => :allow | :refuse}} | {:skipped, String.t()} | {:error, [String.t()]}
    def check(resource, opts) do
      if Gate.selected?(resource, opts) do
        decide(resource, opts)
      else
        {:skipped, "untouched under precommit"}
      end
    end

    defp decide(resource, opts) do
      product = Product.impl(opts[:product])
      gate = Gate.current(opts)
      skip = MapSet.new(Keyword.get(opts, :skip, []))
      written = Map.new(Keyword.get(opts, :written, []))
      bases = bases(product)

      cells =
        for %{name: action, type: type} <- Ash.Resource.Info.actions(resource),
            type in @types,
            {resource, action} not in skip,
            kind <- product.actor_kinds(),
            state <- product.tenant_states(),
            do: {resource, action, kind, state}

      {decisions, failures} =
        Enum.reduce(cells, {%{}, []}, fn cell, {decisions, failures} ->
          case Map.fetch(written, cell) do
            {:ok, {companion, example}} ->
              {Map.put(decisions, cell, run_written(companion, example)), failures}

            :error ->
              case can(cell, bases, product) do
                {:ok, decision} -> {Map.put(decisions, cell, decision), failures}
                {:error, why} -> {decisions, [describe(cell) <> ": " <> why | failures]}
              end
          end
        end)

      wanted = wanted(opts)

      called =
        for {cell, _row_state, _input_class} = call <- calls(cells, decisions, written, gate),
            why = call(call, decisions[cell], wanted.(cell), product),
            why != :ok,
            do: {cell, why}

      failures = Enum.reverse(failures) ++ merged(called, pinned(resource, decisions, opts))

      if failures == [], do: {:ok, decisions}, else: {:error, failures}
    end

    # One failure a cell: its first failing call, told with the pinned row it contradicts.
    defp merged(called, pinned) do
      called = Enum.uniq_by(called, &elem(&1, 0))

      {told, calls} =
        Enum.split_with(called, fn {cell, _why} -> List.keymember?(pinned, cell, 0) end)

      for({_cell, why} <- calls, do: why) ++
        for {cell, line} <- pinned do
          case List.keyfind(told, cell, 0) do
            {^cell, why} -> line <> "; " <> String.replace_prefix(why, describe(cell) <> ": ", "")
            nil -> line
          end
        end
    end

    defp bases(product) do
      for kind <- product.actor_kinds(), state <- product.tenant_states(), into: %{} do
        tenant = product.tenant([]) |> then(&Product.tenant_state!(product, &1, state))
        {actor, scope} = Given.actor(kind, tenant, product)
        {{kind, state}, %{tenant: tenant, actor: actor, scope: scope}}
      end
    end

    defp can({resource, action, kind, state} = cell, bases, product) do
      built = Map.fetch!(bases, {kind, state})
      values = Generated.values(resource, action)
      built = Given.seed_given(values.given, built, resource, product)
      input = Given.resolve(values, [:input], built).input
      :telemetry.execute([:lagrange, :examples, :matrix, :can], %{count: 1}, %{cell: cell})

      subject =
        case Ash.Resource.Info.action(resource, action).type do
          type when type in [:update, :destroy] -> {Map.fetch!(built, :row), action, input}
          :read -> {resource, action}
          :create -> {resource, action, input}
        end

      allowed? =
        Ash.can?(subject, built.actor,
          scope: built.scope,
          run_queries?: true,
          maybe_is: false,
          return_forbidden_error?: false
        )

      {:ok, if(allowed?, do: :allow, else: :refuse)}
    rescue
      error ->
        {:error, "Ash.can? raised #{Exception.message(error)} (product #{inspect(product)})"}
    end

    defp run_written(companion, example) do
      Runner.run(companion, example, %{})

      case Info.example(companion, example).outcome do
        :ok -> :allow
        _refused -> :refuse
      end
    end

    @doc false
    @spec calls([cell()], map(), map(), atom()) :: [call()]
    def calls(cells, decisions, written, gate) do
      derived =
        Enum.filter(cells, &(Map.has_key?(decisions, &1) and not Map.has_key?(written, &1)))

      derived
      |> Enum.group_by(fn {resource, action, _kind, _state} -> {resource, action} end)
      |> Enum.sort_by(fn {_action, [first | _]} -> Enum.find_index(derived, &(&1 == first)) end)
      |> Enum.flat_map(fn {{resource, action}, cells} ->
        dimensions = [
          cells |> Enum.map(&elem(&1, 2)) |> Enum.uniq(),
          cells |> Enum.map(&elem(&1, 3)) |> Enum.uniq(),
          row_states(resource, action),
          input_classes(resource, action)
        ]

        for [kind, state, row_state, input_class] <-
              combinations(dimensions, cells, decisions, gate),
            cell = {resource, action, kind, state},
            cell in cells,
            do: {cell, row_state, input_class}
      end)
    end

    defp combinations(dimensions, cells, decisions, :precommit) do
      if Pairs.interacting?(dimensions) do
        Pairs.rows(dimensions)
      else
        # One dimension varies: there is no pair to cover (`verification/FR-1239/S1`).
        by_decision =
          for {_resource, _action, kind, state} = cell <- Enum.uniq_by(cells, &decisions[&1]),
              do: {cell, kind, state}

        case dimensions do
          [_kinds, _states, [row_state], [input_class]] ->
            for {_cell, kind, state} <- by_decision, do: [kind, state, row_state, input_class]

          _one_cell ->
            Pairs.product(dimensions)
        end
      end
    end

    defp combinations(dimensions, _cells, _decisions, _gate), do: Pairs.product(dimensions)

    # The states a call's row may be in: as generated, and each declared one.
    defp row_states(resource, action) do
      writes? = Ash.Resource.Info.action(resource, action).type in [:update, :destroy]

      if writes? and Verification.Info.verified?(resource),
        do: [:base | Enum.map(Verification.Info.states(resource), & &1.name)],
        else: [:base]
    end

    defp input_classes(resource, action),
      do: if(optional(resource, action) == [], do: [:base], else: [:base, :required])

    defp optional(resource, action) do
      action = Ash.Resource.Info.action(resource, action)
      required = Map.get(action, :require_attributes, [])

      accepted =
        for name <- Map.get(action, :accept) || [],
            attribute = Ash.Resource.Info.attribute(resource, name),
            attribute.allow_nil? or action.type == :update,
            name not in required,
            do: name

      accepted ++ for(argument <- action.arguments, argument.allow_nil?, do: argument.name)
    end

    defp call(
           {{resource, action, kind, state} = cell, row_state, input_class},
           decision,
           wanted,
           product
         ) do
      :telemetry.execute([:lagrange, :examples, :matrix, :call], %{count: 1}, %{
        cell: cell,
        row_state: row_state,
        input_class: input_class
      })

      tenant = product.tenant([]) |> then(&Product.tenant_state!(product, &1, state))
      {actor, scope} = Given.actor(kind, tenant, product)

      values =
        resource |> Generated.values(action) |> varied(resource, action, row_state, input_class)

      built =
        Given.seed_given(
          values.given,
          %{tenant: tenant, actor: actor, scope: scope},
          resource,
          product
        )

      example = %{key: describe(cell), on: :row, values: Given.resolve(values, [:input], built)}
      before = rows(resource, built)
      result = Runner.action(resource, action, example, built)
      base? = row_state == :base and input_class == :base

      judge(
        cell,
        {row_state, input_class},
        base?,
        decision,
        wanted,
        result,
        unchanged(before, rows(resource, built))
      )
    rescue
      error -> "#{describe(cell)}: the call raised #{Exception.message(error)}"
    end

    defp varied(values, resource, action, row_state, input_class) do
      values = if row_state == :base, do: values, else: in_state(values, resource, row_state)

      if input_class == :base,
        do: values,
        else: Map.update!(values, :input, &Map.drop(&1, optional(resource, action)))
    end

    defp in_state(values, resource, state) do
      attributes = resource |> Verification.Info.state(state) |> Map.new()

      Map.update!(values, :given, fn given ->
        Keyword.update!(given, :row, fn {^resource, row} ->
          {resource, Map.merge(row, attributes)}
        end)
      end)
    end

    # Rows that could not be read are not unchanged: nothing was compared.
    defp unchanged(:unreadable, _after), do: :unreadable
    defp unchanged(_before, :unreadable), do: :unreadable
    defp unchanged(before, after_rows), do: before == after_rows

    # A varied row or input an action refuses as invalid decides nothing about
    # access; the base call of an allowed cell passes only on success.
    defp judge(cell, varied, base?, decision, wanted, result, unchanged) do
      refused? = result in [:forbidden, :not_found, :refused]
      open? = match?({:ok, _value}, result)
      at = describe(cell) <> variation(varied)

      cond do
        decision == :allow and base? and not open? ->
          "#{at}: Ash.can? true, the call #{inspect(result)}"

        decision == :refuse and base? and not refused? ->
          "#{at}: Ash.can? false, the call #{short(result)}"

        wanted == :refuse and open? ->
          "#{at}: the catalogue refuses, the call succeeded"

        wanted == :allow and refused? ->
          "#{at}: the catalogue allows, the call #{inspect(result)}"

        decision == :refuse and unchanged == :unreadable ->
          "#{at}: refused, but the matrix could not read #{inspect(elem(cell, 0))}'s rows " <>
            "to show the call changed none"

        decision == :refuse and not unchanged ->
          "#{at}: refused, yet the call changed #{inspect(elem(cell, 0))}'s rows"

        true ->
          :ok
      end
    end

    defp variation({:base, :base}), do: ""

    defp variation({row_state, input_class}),
      do: " (row state #{row_state}, #{input_class} input)"

    defp rows(resource, built) do
      resource
      |> Ash.read!(authorize?: false, scope: built.scope)
      |> Enum.map(&Map.drop(&1, [:__meta__, :__metadata__, :aggregates, :calculations]))
      |> Enum.sort_by(&inspect(Map.get(&1, :id)))
    rescue
      _error -> :unreadable
    end

    defp short({:ok, _value}), do: "succeeded"
    defp short(other), do: inspect(other)

    defp pinned(resource, decisions, opts) do
      case opts[:expected] do
        nil ->
          against_file(resource, decisions, opts)

        expected ->
          against(
            decisions,
            &expected.(elem(&1, 0), elem(&1, 1), elem(&1, 2), elem(&1, 3)),
            "expected:"
          )
      end
    end

    # What the catalogue says of a cell, nil where it holds no row or is being written.
    defp wanted(opts) do
      case opts[:expected] do
        nil ->
          rows =
            if write?(),
              do: %{},
              else:
                opts
                |> Keyword.get(:file, "test/access.matrix")
                |> read()
                |> Map.new(&{&1.key, &1.decision})

          fn cell -> rows |> Map.get(key(cell)) |> decision() end

        expected ->
          fn {resource, action, kind, state} ->
            decision(expected.(resource, action, kind, state))
          end
      end
    end

    defp against_file(resource, decisions, opts) do
      path = Keyword.get(opts, :file, "test/access.matrix")

      if write?() do
        for line <-
              write(path, resource, decisions,
                change: Lagrange.Env.get("LAGRANGE_EXAMPLES_CHANGE")
              ),
            do: {nil, line}
      else
        rows = path |> read() |> Map.new(fn row -> {row.key, row.decision} end)

        against(
          decisions,
          fn cell -> rows |> Map.get(key(cell)) |> decision() end,
          path
        )
      end
    end

    defp against(decisions, expected, source) do
      for {cell, decision} <- Enum.sort(decisions),
          # A generator, not a filter: a cell with no expected decision must reach the nil branch.
          want <- [expected.(cell)],
          want != decision do
        line =
          case want do
            nil ->
              "#{describe(cell)}: no row in #{source}; the run decides #{decision} " <>
                "(write it with mix lagrange.examples.write)"

            want ->
              "#{describe(cell)}: row `#{String.replace(key(cell), "\t", " ")} #{want}` in #{source}, " <>
                "the run decides #{decision}"
          end

        {cell, line}
      end
    end

    defp decision("allow"), do: :allow
    defp decision("refuse"), do: :refuse
    defp decision(:allow), do: :allow
    defp decision(:refuse), do: :refuse
    defp decision(_other), do: nil

    defp write?, do: Lagrange.Env.get("LAGRANGE_EXAMPLES_WRITE") in ["1", "true"]

    @doc """
    Writes `resource`'s `decisions` into the matrix file at `path`, keeping
    every other resource's rows. Returns the failures: each row that would
    turn from `refuse` to `allow` with no `change:`, which is then left as it
    was.
    """
    @spec write(Path.t(), module(), map(), keyword()) :: [String.t()]
    def write(path, resource, decisions, opts) do
      entries =
        for {cell, decision} <- Enum.sort(decisions), do: {key(cell), decision, describe(cell)}

      write_rows(path, Info.key(resource) <> ".", entries, opts)
    end

    @doc """
    Writes `entries`, each `{key, :allow | :refuse, description}`, into the
    matrix file at `path` in place of every row whose key starts with
    `prefix`, under the loosening rule of `write/4`; the routes suite writes
    its `route:` rows through it (`verification/FR-1590`).
    """
    @spec write_rows(
            Path.t(),
            String.t(),
            [{String.t(), :allow | :refuse, String.t()}],
            keyword()
          ) ::
            [String.t()]
    def write_rows(path, prefix, entries, opts) do
      change = opts[:change]

      :global.trans({{__MODULE__, Path.expand(path)}, self()}, fn ->
        old = read(path)
        held = Map.new(old, &{&1.key, &1})

        {rows, failures} =
          Enum.map_reduce(entries, [], fn {key, decision, described}, failures ->
            row = %{key: key, decision: Atom.to_string(decision), change: nil}

            case held[key] do
              %{decision: "refuse"} = was when decision == :allow and is_nil(change) ->
                {was,
                 [
                   "#{described}: row `#{String.replace(key, "\t", " ")}` turns from refuse " <>
                     "to allow with no `# change:` tail; write it with --change <id>"
                   | failures
                 ]}

              %{decision: "refuse"} when decision == :allow ->
                {%{row | change: change}, failures}

              %{decision: same} = was when same == row.decision ->
                {was, failures}

              _new_or_tightened ->
                {row, failures}
            end
          end)

        others = Enum.reject(old, &String.starts_with?(&1.key, prefix))
        body = Enum.sort_by(others ++ rows, & &1.key) |> Enum.map_join("", &render/1)
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, @header <> "\n" <> body)
        Enum.reverse(failures)
      end)
    end

    @doc "The rows of the matrix file at `path`, or none."
    @spec read(Path.t()) :: [%{key: String.t(), decision: String.t(), change: String.t() | nil}]
    def read(path) do
      case File.read(path) do
        {:ok, text} ->
          for line <- String.split(text, "\n"),
              not String.starts_with?(line, "#"),
              String.trim(line) != "",
              do: parse(line)

        {:error, :enoent} ->
          []
      end
    end

    defp parse(line) do
      {body, change} =
        case Regex.run(~r/^(.*?)\s+#\s*change:\s*(\S+)\s*$/, line) do
          [_, body, change] -> {body, change}
          nil -> {String.trim_trailing(line), nil}
        end

      parts = String.split(body, "\t")
      %{key: Enum.join(Enum.drop(parts, -1), "\t"), decision: List.last(parts), change: change}
    end

    defp render(%{key: key, decision: decision, change: nil}), do: "#{key}\t#{decision}\n"

    defp render(%{key: key, decision: decision, change: change}),
      do: "#{key}\t#{decision}  # change: #{change}\n"

    @doc "The row key of a cell: `Resource.action`, kind and state, tab-separated."
    @spec key(cell()) :: String.t()
    def key({resource, action, kind, state}),
      do: Enum.join([Info.key({resource, action}), kind, state], "\t")

    defp describe({resource, action, kind, state}),
      do:
        "#{Info.key({resource, action})} as #{inspect(kind)} in #{inspect(state)}, " <>
          "cell #{kind}, #{state}"
  end
end
