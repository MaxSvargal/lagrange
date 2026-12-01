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

        source ->
          modules = [resource | related(resource, Path.dirname(source))]
          sources = modules |> Enum.map(&source/1) |> Enum.reject(&is_nil/1)

          Enum.any?(touched, fn
            module when is_atom(module) -> module in modules
            path -> Enum.any?(sources, &String.ends_with?(&1, "/" <> path))
          end)
      end
    end

    @doc """
    The modules whose edit touches `resource` besides its own: each policy
    check module it names, and each change and validation module of the
    resource or its actions whose source sits under `dir`, the resource's
    own directory.
    """
    @spec related(module(), Path.t()) :: [module()]
    def related(resource, dir) do
      checks =
        for policy <- Ash.Policy.Info.policies(resource),
            check <- List.wrap(policy.condition) ++ policy.policies,
            module = check_module(check),
            module != nil,
            do: module

      changes =
        for entry <-
              Ash.Resource.Info.changes(resource) ++
                Ash.Resource.Info.validations(resource) ++
                Enum.flat_map(Ash.Resource.Info.actions(resource), &Map.get(&1, :changes, [])),
            module = step_module(entry),
            source = source(module),
            source != nil and String.starts_with?(source, dir <> "/"),
            do: module

      Enum.uniq(checks ++ changes)
    rescue
      _error -> []
    end

    defp check_module(%{check_module: module}), do: module
    defp check_module({module, _opts}) when is_atom(module), do: module
    defp check_module(_check), do: nil

    defp step_module(%{change: {module, _opts}}), do: module
    defp step_module(%{validation: {module, _opts}}), do: module
    defp step_module(_entry), do: nil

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

    defp touched do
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
