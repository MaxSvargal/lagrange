if Mix.env() == :test do
  defmodule Lagrange.Examples.Matrix do
    @moduledoc """
    The access matrix (`verification/FR-1234`, `verification/FR-1239`):
    `use Lagrange.Examples.Matrix, domain: D` derives, for every create,
    update, destroy and read action of `D`'s resources, one cell per actor
    kind and tenant state the product module names. `Ash.can?` decides each
    cell, and a real call with the action's base input must agree with it:
    allowed is no refusal, refused is a forbidden error and no row written.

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

    Under the `:precommit` gate (`Lagrange.Examples.Gate`) the real call runs
    once per action and decision, and only touched resources run; otherwise
    every cell makes its call. Each check and call is a telemetry event,
    `[:lagrange, :examples, :matrix, :can]` and `[..., :call]`. `product:`,
    `resources:`, `skip:` (a list of `{resource, action}`), `gate:` and
    `touched:` are as for the domain suite.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Gate, Generated, Given, Info, Product, Runner}

    @types [:create, :update, :destroy, :read]
    @header "# Resource.action\tactor kind\ttenant state\tallow|refuse (verification/FR-1234)"

    @type cell :: {module(), atom(), atom(), atom()}

    defmacro __using__(opts) do
      domain = Macro.expand(Keyword.fetch!(opts, :domain), __CALLER__)
      only = opts[:resources] && Enum.map(opts[:resources], &Macro.expand(&1, __CALLER__))
      opts = Keyword.drop(opts, [:domain, :resources])

      tests =
        for resource <- Ash.Domain.Info.resources(domain), is_nil(only) or resource in only do
          key = Info.key(resource) <> "/matrix"

          quote do
            @tag subject: unquote(key)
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

      called =
        for cell <- calls(cells, decisions, written, gate),
            do: call(cell, decisions[cell], product)

      pinned = pinned(resource, decisions, opts)
      failures = Enum.reverse(failures) ++ Enum.reject(called, &(&1 == :ok)) ++ pinned

      if failures == [], do: {:ok, decisions}, else: {:error, failures}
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
      built = Given.seed_given(values.given, built, resource)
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
    @spec calls([cell()], map(), map(), atom()) :: [cell()]
    def calls(cells, decisions, written, gate) do
      derived =
        Enum.filter(cells, &(Map.has_key?(decisions, &1) and not Map.has_key?(written, &1)))

      case gate do
        :precommit ->
          derived
          |> Enum.uniq_by(fn {resource, action, _kind, _state} = cell ->
            {resource, action, decisions[cell]}
          end)

        _gate ->
          derived
      end
    end

    defp call({resource, action, kind, state} = cell, decision, product) do
      :telemetry.execute([:lagrange, :examples, :matrix, :call], %{count: 1}, %{cell: cell})
      tenant = product.tenant([]) |> then(&Product.tenant_state!(product, &1, state))
      {actor, scope} = Given.actor(kind, tenant, product)
      values = Generated.values(resource, action)

      built =
        Given.seed_given(values.given, %{tenant: tenant, actor: actor, scope: scope}, resource)

      example = %{key: describe(cell), on: :row, values: Given.resolve(values, [:input], built)}
      before = rows(resource, built)
      result = Runner.action(resource, action, example, built)
      refused? = result in [:forbidden, :not_found, :refused]

      cond do
        decision == :allow and refused? ->
          "#{describe(cell)}: Ash.can? true, the call #{inspect(result)}"

        decision == :refuse and not refused? ->
          "#{describe(cell)}: Ash.can? false, the call #{short(result)}"

        decision == :refuse and rows(resource, built) != before ->
          "#{describe(cell)}: refused, yet the call changed #{inspect(resource)}'s rows"

        true ->
          :ok
      end
    rescue
      error -> "#{describe(cell)}: the call raised #{Exception.message(error)}"
    end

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

    defp against_file(resource, decisions, opts) do
      path = Keyword.get(opts, :file, "test/access.matrix")

      if write?() do
        write(path, resource, decisions, change: Lagrange.Env.get("LAGRANGE_EXAMPLES_CHANGE"))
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
          want = expected.(cell),
          want != decision do
        case want do
          nil ->
            "#{describe(cell)}: no row in #{source}; the run decides #{decision} " <>
              "(write it with mix lagrange.examples.write)"

          want ->
            "#{describe(cell)}: row `#{String.replace(key(cell), "\t", " ")} #{want}` in #{source}, " <>
              "the run decides #{decision}"
        end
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
      change = opts[:change]

      :global.trans({{__MODULE__, Path.expand(path)}, self()}, fn ->
        old = read(path)
        held = Map.new(old, &{&1.key, &1})
        prefix = Info.key(resource) <> "."

        {rows, failures} =
          Enum.map_reduce(Enum.sort(decisions), [], fn {cell, decision}, failures ->
            key = key(cell)
            row = %{key: key, decision: Atom.to_string(decision), change: nil}

            case held[key] do
              %{decision: "refuse"} = was when decision == :allow and is_nil(change) ->
                {was,
                 [
                   "#{describe(cell)}: row `#{String.replace(key, "\t", " ")}` turns from refuse " <>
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
      do: "#{Info.key({resource, action})} as #{inspect(kind)} in #{inspect(state)}"
  end
end
