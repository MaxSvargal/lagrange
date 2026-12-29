defmodule Gatehouse.Tests.Coverage do
  @moduledoc """
  The coverage map of `testing/FR-1381`: which repository modules each test
  file executed, and what each app ran outside every test module.

  Attribution is a pure reducer over cover readings (module name to call
  count) taken at each test module's start and finish and at the suite's
  end. Whatever grew since the last reading counts for every test file that
  was running in between, or for the app's load set when none was.
  Module names are kept as strings so a map read back creates no atoms.
  """

  @type reading :: %{String.t() => non_neg_integer()}
  @type event ::
          {:module_started, module(), Path.t()}
          | {:module_finished, module(), Path.t()}
          | :suite_finished

  @type part :: %{app: String.t(), tests: %{Path.t() => [String.t()]}, load: [String.t()]}

  @doc "A fresh attribution for `app`, starting from `reading`, with `loaded` modules in the load set."
  @spec new(keyword()) :: map()
  def new(opts) do
    opts = Keyword.validate!(opts, app: "", reading: %{}, loaded: [])

    %{
      app: opts[:app],
      last: opts[:reading],
      running: %{},
      tests: %{},
      load: MapSet.new(opts[:loaded])
    }
  end

  @doc "Attributes the growth from the last reading to `reading`, then applies `event`."
  @spec step(map(), event(), reading()) :: map()
  def step(state, event, reading) do
    state
    |> attribute(grown(state.last, reading))
    |> Map.put(:last, reading)
    |> apply_event(event)
  end

  @doc "The recorded part of one VM: sorted module lists per test file and for the load set."
  @spec part(map()) :: part()
  def part(state) do
    %{
      app: state.app,
      tests: Map.new(state.tests, fn {file, mods} -> {file, Enum.sort(mods)} end),
      load: Enum.sort(state.load)
    }
  end

  @doc "Merges parts from several VMs: unions per test file, and per app for the load sets."
  @spec merge([part()]) :: %{tests: map(), load: map()}
  def merge(parts) do
    tests =
      parts
      |> Enum.flat_map(& &1.tests)
      |> Enum.reduce(%{}, fn {file, mods}, acc ->
        Map.update(acc, file, MapSet.new(mods), &MapSet.union(&1, MapSet.new(mods)))
      end)

    load =
      Enum.reduce(parts, %{}, fn part, acc ->
        Map.update(acc, part.app, MapSet.new(part.load), &MapSet.union(&1, MapSet.new(part.load)))
      end)

    %{tests: sorted(tests), load: sorted(load)}
  end

  defp sorted(map), do: Map.new(map, fn {key, set} -> {key, Enum.sort(set)} end)

  defp grown(last, reading) do
    for {mod, count} <- reading, count > Map.get(last, mod, 0), do: mod
  end

  defp attribute(state, []), do: state

  defp attribute(%{running: running} = state, grown) when map_size(running) == 0 do
    %{state | load: Enum.into(grown, state.load)}
  end

  defp attribute(state, grown) do
    tests =
      state.running
      |> Map.values()
      |> Enum.uniq()
      |> Enum.reduce(state.tests, fn file, acc ->
        Map.update(acc, file, MapSet.new(grown), &Enum.into(grown, &1))
      end)

    %{state | tests: tests}
  end

  defp apply_event(state, {:module_started, name, file}),
    do: %{state | running: Map.put(state.running, name, file)}

  defp apply_event(state, {:module_finished, name, _file}),
    do: %{state | running: Map.delete(state.running, name)}

  defp apply_event(state, :suite_finished), do: %{state | running: %{}}
end
