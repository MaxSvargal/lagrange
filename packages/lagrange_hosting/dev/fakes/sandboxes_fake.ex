defmodule Lagrange.Hosting.Sandboxes.Fake do
  @moduledoc """
  `Lagrange.Hosting.Sandboxes` without a mechanism, for `:dev` and `:test`
  (`hosting/FR-007`): every sandbox runs until a release succeeds, and a
  release fails while `fail_next_releases/3` says so. What a test sets
  belongs to its process and the processes whose `$callers` lead back to it
  (`Lagrange.Fake`), so two async tests that share a ref never meet.

      config :lagrange_hosting, Lagrange.Hosting.Sandboxes,
        impl: Lagrange.Hosting.Sandboxes.Fake
  """
  @behaviour Lagrange.Hosting.Sandboxes
  @behaviour Lagrange.Fake

  @key {__MODULE__, :state}

  @impl Lagrange.Hosting.Sandboxes
  def release(ref) do
    Agent.get_and_update(state(), fn state ->
      state = log(state, ref, :release)

      case state.fails do
        %{^ref => {:infinity, reason}} ->
          {{:error, reason}, state}

        %{^ref => {1, reason}} ->
          {{:error, reason}, %{state | fails: Map.delete(state.fails, ref)}}

        %{^ref => {count, reason}} ->
          {{:error, reason}, put_in(state.fails[ref], {count - 1, reason})}

        %{} ->
          {:ok, %{state | released: MapSet.put(state.released, ref)}}
      end
    end)
  end

  @impl Lagrange.Hosting.Sandboxes
  def running?(ref) do
    Agent.get_and_update(state(), fn state ->
      {not MapSet.member?(state.released, ref), log(state, ref, :running?)}
    end)
  end

  @impl Lagrange.Hosting.Sandboxes
  def fail_next_releases(ref, count, reason)
      when (is_integer(count) and count > 0) or count == :infinity do
    Agent.update(state(), &put_in(&1.fails[ref], {count, reason}))
  end

  @doc "Scripts `{:fail, count, reason}` for `ref`, as `fail_next_releases/3` does."
  @impl Lagrange.Fake
  def script(ref, {:fail, count, reason}), do: fail_next_releases(ref, count, reason)

  @doc "Clears what the calling test set and logged."
  @impl Lagrange.Fake
  def reset do
    case Lagrange.Engine.Binding.lookup(@key) do
      nil -> :ok
      agent -> Agent.update(agent, fn _ -> empty() end)
    end
  end

  @doc "The calls the calling test's code made for `ref`, `:release` or `:running?`, in order."
  @impl Lagrange.Fake
  def calls(ref) do
    case Lagrange.Engine.Binding.lookup(@key) do
      nil -> []
      agent -> agent |> Agent.get(& &1.calls) |> Enum.reverse() |> Enum.flat_map(&call(&1, ref))
    end
  end

  defp call({ref, name}, ref), do: [name]
  defp call(_other, _ref), do: []

  defp log(state, ref, name), do: %{state | calls: [{ref, name} | state.calls]}

  defp empty, do: %{fails: %{}, released: MapSet.new(), calls: []}

  # The calling test's state, started in this process when no process on its
  # `$callers` chain holds one.
  defp state do
    case Lagrange.Engine.Binding.lookup(@key) do
      nil ->
        {:ok, agent} = Agent.start_link(&empty/0)
        Process.put(@key, agent)
        agent

      agent ->
        agent
    end
  end
end
