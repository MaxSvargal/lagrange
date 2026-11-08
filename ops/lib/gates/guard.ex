defmodule Ops.Gates.Guard do
  @moduledoc """
  Fails a gate run in which the Mix project or working directory of the gate's
  VM changed while a step other than an `alone` step ran (`testing/FR-1117`).
  """

  @counter {__MODULE__, :alone}

  @doc "Starts sampling the project and working directory against what they are now. Run it before steps fan out: it creates the alone counter."
  def start do
    if :persistent_term.get(@counter, nil) == nil,
      do: :persistent_term.put(@counter, :counters.new(1, []))

    parent = self()
    expected = state()
    alone = :persistent_term.get(@counter)
    %{sampler: spawn(fn -> sample(parent, expected, alone) end), expected: expected}
  end

  @doc "Stops sampling; the distinct states seen that differ from the start."
  def stop(%{sampler: sampler}) do
    Process.exit(sampler, :kill)
    drain([])
  end

  @doc "Runs an `alone` step, which may change the project and working directory."
  def alone(fun) do
    case :persistent_term.get(@counter, nil) do
      nil ->
        fun.()

      counter ->
        :counters.add(counter, 1, 1)

        try do
          fun.()
        after
          :counters.sub(counter, 1, 1)
        end
    end
  end

  defp sample(parent, expected, alone) do
    before = :counters.get(alone, 1)
    now = state()
    after_ = :counters.get(alone, 1)
    if now != expected and before == 0 and after_ == 0, do: send(parent, {__MODULE__, now})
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
