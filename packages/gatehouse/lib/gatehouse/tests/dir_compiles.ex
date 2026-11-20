defmodule Gatehouse.Tests.DirCompiles do
  @moduledoc """
  The compiles of one lane run's directories (`testing/FR-1229`,
  `testing/FR-1330`), each once its builds are ready (`testing/FR-1124`,
  design D10a of `spend-the-prepush-on-what-changed`). The directories of a
  group share a build path and compile in turn; at most `jobs` compiles run
  at once, and a directory still waiting for its builds holds none. A
  directory's result is its failures, `[]` when it compiled, or `:stopped`
  when the run stopped before its compile started.
  """
  @moduledoc tier: :internal

  @typedoc "A directory: its key, its wait (`:ok` or failures) and its compile (failures)."
  @type item :: {term(), (-> :ok | [term()]), (-> [term()])}

  @typedoc "A directory's result."
  @type result :: [term()] | :stopped

  @doc "Starts the compiles of `groups`, linked to the caller; `stop` is the run's stop flag."
  @spec start([[item()]], pos_integer(), :atomics.atomics_ref()) :: pid()
  def start(groups, jobs, stop) do
    spawn_link(fn ->
      board = self()
      slots = spawn_link(fn -> slots(jobs, :queue.new()) end)
      for group <- groups, do: spawn_link(fn -> run_group(group, board, slots, stop) end)
      total = groups |> List.flatten() |> length()
      loop(%{results: %{}, waiting: %{}, all: [], total: total, slots: slots})
    end)
  end

  @doc "Waits for the result of the directory `key`."
  @spec result(pid(), term()) :: result()
  def result(board, key), do: ask(board, {:get, key})

  @doc "Waits for every directory's result: `%{key => result}`."
  @spec results(pid()) :: %{term() => result()}
  def results(board), do: ask(board, :all)

  @doc "Ends the compiles' processes once every result is in."
  @spec close(pid()) :: :ok
  def close(board) do
    Process.unlink(board)
    send(board, :close)
    :ok
  end

  defp ask(board, request) do
    ref = make_ref()
    send(board, {request, self(), ref})

    receive do
      {^ref, answer} -> answer
    end
  end

  defp loop(state) do
    receive do
      {:put, key, result} ->
        {waiters, waiting} = Map.pop(state.waiting, key, [])
        for {pid, ref} <- waiters, do: send(pid, {ref, result})

        loop(
          answer_all(%{state | results: Map.put(state.results, key, result), waiting: waiting})
        )

      {{:get, key}, pid, ref} when is_map_key(state.results, key) ->
        send(pid, {ref, state.results[key]})
        loop(state)

      {{:get, key}, pid, ref} ->
        loop(%{state | waiting: Map.update(state.waiting, key, [{pid, ref}], &[{pid, ref} | &1])})

      {:all, pid, ref} ->
        loop(answer_all(%{state | all: [{pid, ref} | state.all]}))

      :close ->
        Process.unlink(state.slots)
        Process.exit(state.slots, :kill)
    end
  end

  defp answer_all(%{results: results, total: total} = state) when map_size(results) == total do
    for {pid, ref} <- state.all, do: send(pid, {ref, results})
    %{state | all: []}
  end

  defp answer_all(state), do: state

  defp run_group(group, board, slots, stop) do
    for {key, ready, compile} <- group do
      result =
        with :ok <- running(stop), :ok <- ready.(), :ok <- running(stop) do
          send(slots, {:take, self()})

          receive do
            :go -> :ok
          end

          try do
            compile.()
          after
            send(slots, :give)
          end
        end

      send(board, {:put, key, result})
    end
  end

  defp running(stop), do: if(:atomics.get(stop, 1) == 0, do: :ok, else: :stopped)

  # At most `free` compiles at once, the waiting ones in turn.
  defp slots(free, queue) do
    receive do
      {:take, pid} when free > 0 ->
        send(pid, :go)
        slots(free - 1, queue)

      {:take, pid} ->
        slots(free, :queue.in(pid, queue))

      :give ->
        case :queue.out(queue) do
          {{:value, pid}, queue} ->
            send(pid, :go)
            slots(free, queue)

          {:empty, queue} ->
            slots(free + 1, queue)
        end
    end
  end
end
