if Mix.env() == :test do
  defmodule Lagrange.Examples.Gate do
    @moduledoc """
    The gate a derived suite runs under and what it costs there
    (`verification/FR-1239`). The gate is `gate:` on the suite, else the
    `LAGRANGE_GATE` environment variable (`precommit`, `prepush` or
    `nightly`), else `config :lagrange_resource, Lagrange.Examples, gate:`,
    else `:prepush`. Under `:precommit` the access matrix makes one real call
    per action and decision, and only the resources a diff touches run.

    `runs:` under the same config, `[precommit: n, prepush: n, nightly: n]`,
    sets the property count per gate; precommit's may not exceed prepush's,
    nor prepush's nightly's. Without it, `:stream_data`'s `max_runs` holds.
    """
    @moduledoc tier: :internal

    @compile {:no_warn_undefined, [Gatehouse.Touched, Gatehouse.Config]}

    @gates [:precommit, :prepush, :nightly]
    @platform [:elixir, :stdlib, :kernel, :logger, :ex_unit, :mix, :eex, :iex, :compiler]
    @harness [:lagrange_test_kit, :gatehouse]

    @doc "The gate of a run: `opts[:gate]`, the environment or the config."
    @spec current(keyword()) :: :precommit | :prepush | :nightly
    def current(opts \\ []) do
      gate =
        opts[:gate] || env() || Keyword.get(config(), :gate) || :prepush

      if gate in @gates,
        do: gate,
        else: raise(ArgumentError, "gate #{inspect(gate)} is not one of #{inspect(@gates)}")
    end

    defp env do
      case Lagrange.Env.get("LAGRANGE_GATE") do
        nil -> nil
        "" -> nil
        name -> Enum.find(@gates, &(Atom.to_string(&1) == name)) || name
      end
    end

    @doc "The property count of a run under the current gate (`verification/FR-019`)."
    @spec runs(keyword()) :: pos_integer()
    def runs(opts \\ []) do
      case Keyword.get(config(), :runs) do
        nil -> Lagrange.Config.fetch_env!(:stream_data, :max_runs)
        profile -> profile |> profile!() |> Keyword.fetch!(current(opts))
      end
    end

    @doc "`profile` when each gate has a count and the counts do not fall from gate to gate."
    @spec profile!(keyword()) :: keyword()
    def profile!(profile) do
      counts = Enum.map(@gates, &Keyword.get(profile, &1))

      cond do
        Enum.any?(counts, &(not is_integer(&1) or &1 < 1)) ->
          raise ArgumentError, "runs: needs a positive count for each of #{inspect(@gates)}"

        counts != Enum.sort(counts) ->
          raise ArgumentError,
                "runs: precommit <= prepush <= nightly, got #{inspect(Enum.zip(@gates, counts))}"

        true ->
          profile
      end
    end

    @doc """
    Whether `resource`'s derived suite runs: always, except under
    `:precommit`, where it runs only when it is touched: its own source, a
    module of `related/2` or, given as modules, one of those is among the
    touched files (`touched:` in `opts`, a list of paths or modules, or
    `:all`, else the gate's diff through `Gatehouse.Touched` when loaded). A
    resource with no source file on disk, such as one compiled from a string,
    always runs under the gate's diff, since no diff can name it; a
    `touched:` list names it only as a module.
    """
    @spec selected?(module(), keyword()) :: boolean()
    def selected?(resource, opts \\ []) do
      case current(opts) do
        :precommit ->
          case Keyword.fetch(opts, :touched) do
            {:ok, touched} -> touched?(resource, touched, :named)
            :error -> touched?(resource, touched(), :diff)
          end

        _gate ->
          true
      end
    end

    defp touched?(_resource, :all, _from), do: true

    defp touched?(resource, touched, from) do
      case source(resource) do
        nil when from == :diff ->
          true

        nil ->
          resource in touched

        _source ->
          everywhere?(touched) or related?(resource, touched)
      end
    end

    # A config file reaches every resource through the app env it sets, and the kit's sources
    # through the suite each runs.
    defp everywhere?(touched) do
      Enum.any?(touched, fn
        path when is_binary(path) -> path =~ ~r{(^|/)config/[^/]+\.exs$} or kit_path?(path)
        module -> kit_path?(source(module) || "")
      end)
    end

    defp related?(resource, touched) do
      modules = [resource | related(resource)]
      sources = modules |> Enum.map(&source/1) |> Enum.reject(&is_nil/1)

      Enum.any?(touched, fn
        module when is_atom(module) -> module in modules
        path -> Enum.any?(sources, &String.ends_with?(&1, "/" <> path))
      end)
    rescue
      # Unknown is never untouched: a module whose dependencies cannot be read runs.
      _error -> true
    end

    @doc """
    The modules whose edit touches `module` besides its own, as the compiler
    sees them: each module its compiled code names and, for a resource, its
    DSL (policy checks, changes, validations, preparations, calculations,
    manual and run modules, fragments, its domain and related resources),
    then, through each of those that is no resource or domain, the modules its
    code names and the app env of each application its code names, such as
    the check a delegating check reads from config. Only modules with a source
    outside `deps/` count, and none of the derived suites' own machinery,
    whose edit touches every resource. Raises when `module` is not loaded or
    a compiled module cannot be read.
    """
    @spec related(module()) :: [module()]
    def related(module) do
      unless Code.ensure_loaded?(module),
        do: raise(ArgumentError, "#{inspect(module)} is not loaded")

      key = {__MODULE__, :related, module}

      case :persistent_term.get(key, nil) do
        nil ->
          apps =
            for {app, _description, _version} <- Application.loaded_applications(),
                app not in @platform and app not in @harness,
                into: MapSet.new(),
                do: app

          dsl = if Spark.Dsl.is?(module, Ash.Resource), do: module.spark_dsl_config(), else: []
          own_app = List.wrap(Application.get_application(module))
          roots = nodes(atoms(dsl, []) ++ references(module) ++ own_app, apps)
          seen = closure(roots, MapSet.new([module]), apps)
          related = for node <- seen, is_atom(node), node != module, do: node
          related = Enum.sort(related)
          :persistent_term.put(key, related)
          related

        related ->
          related
      end
    end

    # Each node `queue` reaches: own modules and, as `{:app, app}`, the loaded applications
    # (`apps`) whose env a module's code names, such as the check a delegating check calls.
    defp closure([], seen, _apps), do: seen

    defp closure([node | rest], seen, apps) do
      if MapSet.member?(seen, node),
        do: closure(rest, seen, apps),
        else: closure(next(node, apps) ++ rest, MapSet.put(seen, node), apps)
    end

    # The nodes one step from `node`: none past a resource or a domain, which a suite of its
    # own covers. A module's object code is read once per run; an app's env, which a test may
    # change, each time.
    defp next({:app, app}, apps), do: nodes(atoms(Application.get_all_env(app), []), apps)

    defp next(module, apps) do
      key = {__MODULE__, :next, module}

      case :persistent_term.get(key, nil) do
        nil ->
          next =
            if Spark.Dsl.is?(module, Ash.Resource) or Spark.Dsl.is?(module, Ash.Domain),
              do: [],
              else:
                nodes(references(module) ++ List.wrap(Application.get_application(module)), apps)

          :persistent_term.put(key, next)
          next

        next ->
          next
      end
    end

    defp nodes(atoms, apps) do
      for atom <- Enum.uniq(atoms),
          node = node(atom, apps),
          do: node
    end

    defp node(atom, apps) do
      cond do
        MapSet.member?(apps, atom) -> {:app, atom}
        alias?(atom) and own?(atom) -> atom
        true -> nil
      end
    end

    defp alias?(atom), do: String.starts_with?(Atom.to_string(atom), "Elixir.")

    # A module of this repository: loaded, with its source on disk, outside `deps/` and the
    # suites' machinery.
    defp own?(module) do
      case source(module) do
        nil -> false
        source -> not String.contains?(source, "/deps/") and not harness?(module)
      end
    end

    # The derived suites' machinery: the kit and the gate's tooling, which no resource's code
    # runs. An edit to the kit's sources runs every suite instead; to the tooling, none.
    defp harness?(module) do
      Application.get_application(module) in (@harness ++ @platform) or
        kit_path?(source(module) || "")
    end

    defp kit_path?(path), do: path =~ ~r{(^|/)(test_kit|lagrange_test_kit/lib)/}

    # The atoms `module`'s compiled code names: its atom table and its literals. A module
    # compiled in memory, from a string or a test's file, has no object code to read.
    defp references(module) do
      case :code.which(module) do
        path when is_list(path) and path != [] ->
          case :beam_lib.chunks(path, [:atoms, ~c"LitT"], [:allow_missing_chunks]) do
            {:ok, {_module, [{:atoms, atoms}, {_lit, literals}]}} ->
              Enum.map(atoms, &elem(&1, 1)) ++ atoms(literals(literals), [])

            {:error, :beam_lib, reason} ->
              raise ArgumentError, "cannot read #{inspect(module)}: #{inspect(reason)}"
          end

        _in_memory ->
          []
      end
    end

    defp literals(:missing_chunk), do: []
    defp literals(<<0::32, table::binary>>), do: literal_terms(table)
    defp literals(<<_size::32, packed::binary>>), do: literal_terms(:zlib.uncompress(packed))

    defp literal_terms(<<_count::32, entries::binary>>), do: literal_terms(entries, [])
    defp literal_terms(<<>>, terms), do: terms

    defp literal_terms(<<size::32, term::binary-size(size), rest::binary>>, terms),
      do: literal_terms(rest, [:erlang.binary_to_term(term) | terms])

    # The atoms anywhere in `term`, a function's module among them.
    defp atoms(term, acc) when is_atom(term), do: [term | acc]
    defp atoms([head | tail], acc), do: atoms(tail, atoms(head, acc))
    defp atoms(term, acc) when is_tuple(term), do: atoms(Tuple.to_list(term), acc)
    defp atoms(term, acc) when is_map(term), do: atoms(Map.to_list(term), acc)

    defp atoms(term, acc) when is_function(term),
      do: [elem(Function.info(term, :module), 1) | acc]

    defp atoms(_term, acc), do: acc

    # The source file of `module`, nil for one compiled from no file.
    defp source(module) do
      with true <- is_atom(module) and Code.ensure_loaded?(module),
           source when is_list(source) <- module.module_info(:compile)[:source],
           source = List.to_string(source),
           true <- File.regular?(source) do
        source
      else
        _ -> nil
      end
    end

    # The gate's diff, read once per run (finding 10 of the kit's verification).
    defp touched do
      case :persistent_term.get({__MODULE__, :touched}, nil) do
        nil ->
          touched = diff()
          :persistent_term.put({__MODULE__, :touched}, touched)
          touched

        touched ->
          touched
      end
    end

    defp diff do
      if Code.ensure_loaded?(Gatehouse.Touched) do
        case Gatehouse.Touched.files(Gatehouse.Config.root()) do
          :all -> :all
          files -> Enum.to_list(files)
        end
      else
        :all
      end
    end

    defp config, do: Lagrange.Config.get_env(:lagrange_resource, Lagrange.Examples, [])
  end
end
