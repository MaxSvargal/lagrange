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
    `:precommit`, where it runs only when its source is among the touched
    files (`touched:` in `opts`, a list of paths or resources, or `:all`, else the gate's
    diff through `Gatehouse.Touched` when loaded).
    """
    @spec selected?(module(), keyword()) :: boolean()
    def selected?(resource, opts \\ []) do
      case current(opts) do
        :precommit -> touched?(resource, Keyword.get_lazy(opts, :touched, &touched/0))
        _gate -> true
      end
    end

    defp touched?(_resource, :all), do: true

    defp touched?(resource, touched) do
      source = resource.module_info(:compile)[:source] |> List.to_string()

      Enum.any?(touched, fn
        module when is_atom(module) -> module == resource
        path -> String.ends_with?(source, "/" <> path)
      end)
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
