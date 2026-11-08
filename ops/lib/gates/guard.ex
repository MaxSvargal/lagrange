defmodule Ops.Gates.Guard do
  @moduledoc """
  Fails a gate run in which the Mix project or working directory of the gate's
  VM changed while a step other than an `alone` step ran (`testing/FR-1117`).
  """

  @counter {__MODULE__, :alone}

  @doc "Starts sampling the project and working directory against what they are now."
  def start do
    parent = self()
    expected = state()
    alone = alone_counter()
    %{sampler: spawn(fn -> sample(parent, expected, alone) end), expected: expected}
  end

  @doc "Stops sampling; the distinct states seen that differ from the start."
  def stop(%{sampler: sampler}) do
    Process.exit(sampler, :kill)
    drain([])
  end

  @doc "Runs an `alone` step, which may change the project and working directory."
  def alone(fun) do
    counter = alone_counter()
    :counters.add(counter, 1, 1)

    try do
      fun.()
    after
      :counters.sub(counter, 1, 1)
    end
  end

  defp alone_counter do
    case :persistent_term.get(@counter, nil) do
      nil ->
        counter = :counters.new(1, [])
        :persistent_term.put(@counter, counter)
        counter

      counter ->
        counter
    end
  end

  defp sample(parent, expected, alone) do
    now = state()
    if now != expected and :counters.get(alone, 1) == 0, do: send(parent, {__MODULE__, now})
    Process.sleep(2)
    sample(parent, expected, alone)
  end

  defp drain(seen) do
    receive do
      {__MODULE__, now} -> drain([now | seen])
    after
      0 -> seen |> Enum.uniq() |> Enum.reverse()
    end
  end

  defp state, do: {Mix.Project.get(), File.cwd!()}
end
