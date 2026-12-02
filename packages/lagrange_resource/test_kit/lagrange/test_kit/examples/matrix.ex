if Mix.env() == :test do
  defmodule Lagrange.Examples.Matrix do
    @moduledoc """
    The access matrix of a domain suite (`verification/FR-1234`): one cell
    per action, actor kind and tenant state of the product module, decided
    by `Ash.can?` and by a real call from the action's base input. A cell
    whose two answers disagree fails, naming the cell and both answers.

    Each decision is pinned in a committed matrix file, `access.matrix` by
    default: one tab-separated row `Resource.action  kind  state  allow|refuse`
    per cell. A cell missing from the file, or decided otherwise than its
    row, fails. `mix lagrange.examples.matrix --write` adds rows freely and
    turns a `refuse` row into `allow` only with `--change <id>`, written as
    the row's `# change:` tail. `expected: fun` takes each cell's decision
    from the product's own oracle instead of the file.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Gate, Generated, Given, Info, Product, Runner}

    @type cell :: {module(), atom(), atom(), atom()}
    @type decision :: :allow | :refuse
    @type row :: %{decision: decision(), change: String.t() | nil, line: pos_integer()}

    @file_name "access.matrix"
    @header """
    # The access matrix (verification/FR-1234): Resource.action, actor kind,
    # tenant state, and allow or refuse, tab-separated. Written by
    # `mix lagrange.examples.matrix --write`; a row turns from refuse to allow
    # only with a `# change: <id>` tail.
    """
    @tail ~r/\s+#\s*change:\s*(\S+)\s*$/

    @doc "The cells of `{resource, action}` for each actor kind and tenant state of `product`."
    @spec cells({module(), atom()}, module()) :: [cell()]
    def cells({resource, action}, product) do
      for kind <- product.actor_kinds(),
          state <- product.tenant_states(),
          do: {resource, action, kind, state}
    end

    @doc "The row key of `cell`: `Resource.action`, the kind and the state."
    @spec key(cell()) :: String.t()
    def key({resource, action, kind, state}),
      do: Enum.join([Info.key({resource, action}), kind, state], "\t")

    @doc """
    The `matrix:` option of a domain suite as a keyword list: `true` is the
    default file, a string a file path, and a keyword list names `file:`,
    `expected:` or `written:`.
    """
    @spec options(boolean() | String.t() | keyword()) :: keyword() | nil
    def options(false), do: nil
    def options(nil), do: nil
    def options(true), do: [file: @file_name]
    def options(path) when is_binary(path), do: [file: path]
    def options(opts) when is_list(opts), do: Keyword.put_new(opts, :file, @file_name)

    @doc """
    The cells of `subject`, each with the source that decides it: a written
    example `{companion, name}` from `written:`, which replaces the cell's
    derived one (`verification/FR-1234/S5`), or `:derived`.
    """
    @spec plan({module(), atom()}, module(), keyword()) ::
            [{cell(), :derived | {module(), atom()}}]
    def plan(subject, product, opts) do
      written = Map.new(Keyword.get(opts, :written, []))
      for cell <- cells(subject, product), do: {cell, Map.get(written, cell, :derived)}
    end

    @doc """
    Runs `cell` from its source and checks its decision against the pinned
    row, or records it while the matrix is being written.
    """
    @spec run(cell(), :derived | {module(), atom()}, module(), keyword()) :: decision()
    def run(cell, :derived, product, opts), do: pin!(cell, decide(cell, product, opts), opts)

    def run(cell, {companion, name}, _product, opts) do
      :ok = Runner.run(companion, name, %{})

      decision =
        if Info.example(companion, name).outcome in [:forbidden, :refused],
          do: :refuse,
          else: :allow

      pin!(cell, decision, opts)
    end

    @doc """
    Decides `cell` through `Ash.can?` and the real call, and returns `:allow`
    or `:refuse`. Raises when the two disagree: allowed with a forbidden call,
    or refused with a call that is not forbidden or that wrote a row. Under
    the `:precommit` gate the real call runs for the first cell of each
    action and decision only (`Lagrange.Examples.Gate`, `verification/FR-1239`).
    Each check emits `[:lagrange, :examples, :matrix, :can]` and each real
    call `[:lagrange, :examples, :matrix, :call]`, with the cell.
    """
    @spec decide(cell(), module(), keyword()) :: decision()
    def decide({resource, name, kind, state} = cell, product, opts \\ []) do
      action = Ash.Resource.Info.action(resource, name)
      values = Generated.values(resource, name)
      built = Given.seeded(values, product, resource, Given.base(kind, product, state))
      values = Given.resolve(values, [:input], built)
      on = if action.type in [:update, :destroy], do: :row
      example = %{key: Info.key({resource, name}, :matrix), outcome: :ok, on: on, values: values}
      prepared = Runner.prepare(resource, action, example, built)
      can? = Ash.can?(prepared, built.actor, scope: built.scope)
      :telemetry.execute([:lagrange, :examples, :matrix, :can], %{}, %{cell: cell})

      if Gate.call?({resource, name}, can?, opts),
        do: call(cell, can?, example, built, product),
        else: if(can?, do: :allow, else: :refuse)
    end

    defp call({resource, name, _kind, _state} = cell, can?, example, built, product) do
      :telemetry.execute([:lagrange, :examples, :matrix, :call], %{}, %{cell: cell})
      before = rows(resource, built, product)
      result = answer(Runner.action(resource, name, example, built))
      written? = rows(resource, built, product) != before

      case {can?, result, written?} do
        {true, :forbidden, _written?} ->
          disagree!(cell, "Ash.can? true, the call forbidden")

        {true, _call, _written?} ->
          :allow

        {false, :forbidden, false} ->
          :refuse

        {false, :forbidden, true} ->
          disagree!(cell, "Ash.can? false, the call forbidden but a row written")

        {false, result, _written?} ->
          disagree!(cell, "Ash.can? false, the call #{inspect(result)}")
      end
    end

    @doc """
    Checks `decision` against the cell's expected value: `expected:`'s answer
    when given, else the row of the matrix file. While the matrix is being
    written, records the decision instead. Returns `decision`.
    """
    @spec pin!(cell(), decision(), keyword()) :: decision()
    def pin!(cell, decision, opts) do
      path = Keyword.get(opts, :file, @file_name)

      case {Keyword.get(opts, :expected), recording?()} do
        {nil, true} ->
          :ets.insert(__MODULE__, {{path, key(cell)}, decision})

        {nil, false} ->
          compare!(cell, decision, path)

        {expected, _recording?} ->
          wanted = expected.(cell)

          if wanted != decision,
            do: fail!(cell, "the product's oracle says #{wanted}, the run decided #{decision}")
      end

      decision
    end

    defp compare!(cell, decision, path) do
      case Map.fetch(read(path), key(cell)) do
        {:ok, %{decision: ^decision}} ->
          :ok

        {:ok, row} ->
          fail!(
            cell,
            "#{path}:#{row.line} says #{row.decision}, the run decided #{decision}"
          )

        :error ->
          fail!(
            cell,
            "#{path} has no row; the run decided #{decision}. " <>
              "Write it with `mix lagrange.examples.matrix --write`"
          )
      end
    end

    @doc "Whether the decisions of this run are recorded for `write/3`."
    @spec recording?() :: boolean()
    def recording?, do: :ets.whereis(__MODULE__) != :undefined

    @doc "Starts recording decisions in the calling process; `recorded/0` reads them."
    @spec record() :: :ok
    def record do
      :ets.new(__MODULE__, [:named_table, :public, :set])
      :ok
    end

    @doc "The decisions recorded by file path, each a map of row key to decision."
    @spec recorded() :: %{Path.t() => %{String.t() => decision()}}
    def recorded do
      __MODULE__
      |> :ets.tab2list()
      |> Enum.group_by(fn {{path, _key}, _decision} -> path end, fn {{_path, key}, decision} ->
        {key, decision}
      end)
      |> Map.new(fn {path, rows} -> {path, Map.new(rows)} end)
    end

    @doc "The rows of the matrix file at `path` by key; none when it is missing."
    @spec read(Path.t()) :: %{String.t() => row()}
    def read(path) do
      if File.regular?(path), do: parse(File.read!(path)), else: %{}
    end

    @doc false
    @spec parse(String.t()) :: %{String.t() => row()}
    def parse(text) do
      text
      |> String.split("\n")
      |> Enum.with_index(1)
      |> Enum.reject(fn {line, _n} ->
        String.trim(line) == "" or String.starts_with?(line, "#")
      end)
      |> Map.new(fn {line, n} ->
        change = with [_, id] <- Regex.run(@tail, line), do: id

        [resource_action, kind, state, decision] =
          line
          |> String.replace(@tail, "")
          |> String.split("\t", trim: true)
          |> Enum.map(&String.trim/1)

        {Enum.join([resource_action, kind, state], "\t"),
         %{decision: decision(decision, n), change: change, line: n}}
      end)
    end

    defp decision("allow", _n), do: :allow
    defp decision("refuse", _n), do: :refuse

    defp decision(other, n),
      do:
        raise(ArgumentError, "access matrix line #{n}: #{inspect(other)} is not allow or refuse")

    @doc """
    Writes `decisions` (row key to decision) into the matrix file at `path`.
    New rows join, rows this run did not decide stay, and a row that tightens
    is rewritten. A row that turns from `refuse` to `allow` is written only
    with `change:`, as its `# change:` tail; otherwise nothing is written and
    the error names each such row (`verification/FR-1234/S4`).
    """
    @spec write(Path.t(), %{String.t() => decision()}, keyword()) :: :ok
    def write(path, decisions, opts \\ []) do
      change = Keyword.get(opts, :change)
      old = read(path)

      loosened =
        for {key, :allow} <- decisions,
            match?(%{decision: :refuse}, old[key]),
            do: {key, old[key]}

      if loosened != [] and is_nil(change) do
        rows = Enum.map_join(loosened, "\n", fn {key, row} -> "  #{path}:#{row.line} #{key}" end)

        raise ArgumentError,
              "the access matrix is not written: these rows turn from refuse to allow " <>
                "without a `# change:` tail; pass --change <id> naming the change that " <>
                "decided it:\n" <> rows
      end

      kept = Map.new(old, fn {key, row} -> {key, {row.decision, row.change}} end)

      rows =
        Enum.reduce(decisions, kept, fn {key, decision}, rows ->
          case rows[key] do
            {^decision, tail} -> Map.put(rows, key, {decision, tail})
            {:refuse, _tail} when decision == :allow -> Map.put(rows, key, {:allow, change})
            _other -> Map.put(rows, key, {decision, nil})
          end
        end)

      body =
        rows
        |> Enum.sort()
        |> Enum.map_join("", fn
          {key, {decision, nil}} -> "#{key}\t#{decision}\n"
          {key, {decision, tail}} -> "#{key}\t#{decision}  # change: #{tail}\n"
        end)

      File.mkdir_p!(Path.dirname(path))
      File.write!(path, @header <> body)
    end

    defp answer({:ok, _value}), do: :ok
    defp answer(other), do: other

    defp rows(resource, built, product) do
      fields = resource |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)

      resource
      |> Ash.read!(authorize?: false, scope: Product.scope(product, built.tenant, nil))
      |> Enum.map(&Map.take(&1, fields))
      |> Enum.sort()
    end

    defp disagree!(cell, answers), do: fail!(cell, answers)

    defp fail!(cell, message) do
      raise ExUnit.AssertionError,
        message: "access matrix cell #{inspect(key(cell))}: #{message}"
    end
  end
end
