defmodule Gatehouse.HeavyRun.Board do
  @moduledoc """
  The lane boards of a heavy run, beside its seat's record
  (`testing/FR-1512`): a step inside the run publishes its running and
  waiting lanes and the idle cores, and the queue reads whether the run
  leaves its seat idle enough for a guest. A board counts while it names the
  record's token and is fresh; a run with several is idle over all of them.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun
  alias Gatehouse.HeavyRun.{Records, Seat}

  @tick_ms 5_000
  @fresh_s 30
  @idle_lanes 2

  @type t :: %{
          running: non_neg_integer(),
          waiting: non_neg_integer(),
          idle: non_neg_integer() | nil
        }

  @doc """
  Runs `fun`, publishing the board `read` answers now and every
  #{div(@tick_ms, 1000)} s while it runs; nil publishes none. Outside a heavy
  run it only runs `fun`.
  """
  @spec publishing((-> t() | nil), (-> result)) :: result when result: term()
  def publishing(read, fun) do
    case HeavyRun.inside() do
      nil ->
        fun.()

      {port, token} ->
        name = "#{System.pid()}-#{System.unique_integer([:positive])}"
        path = Records.path(port) <> ".board-" <> name
        task = Task.async(fn -> loop(read, path, token) end)

        try do
          fun.()
        after
          Task.shutdown(task, :brutal_kill)
          File.rm(path)
        end
    end
  end

  # A board that cannot be written is one the queue does not read.
  defp loop(read, path, token) do
    if board = read.() do
      row = Map.merge(board, %{token: token, at: System.os_time(:second)})
      temporary = String.replace(path, ".board-", ".writing-")
      with :ok <- File.write(temporary, JSON.encode!(row)), do: File.rename(temporary, path)
    end

    Process.sleep(@tick_ms)
    loop(read, path, token)
  end

  @doc """
  Whether the holder `record` of seat `port` has no waiting lane, at most
  #{@idle_lanes} running ones and at least half the seat's cores idle.
  """
  @spec idle?(pos_integer(), map()) :: boolean()
  def idle?(port, record) do
    case boards(port, record["token"]) do
      [] ->
        false

      boards ->
        Enum.sum_by(boards, & &1["running"]) <= @idle_lanes and
          Enum.all?(boards, &(&1["waiting"] == 0)) and
          Enum.all?(boards, &(is_number(&1["idle"]) and &1["idle"] * 2 >= Seat.cpus()))
    end
  end

  defp boards(port, token) do
    now = System.os_time(:second)

    for path <- Path.wildcard(Records.path(port) <> ".board-*"),
        {:ok, text} <- [File.read(path)],
        {:ok, %{"token" => ^token, "at" => at} = board} <- [JSON.decode(text)],
        now - at <= @fresh_s,
        do: board
  end

  @doc "Removes the boards left beside seat `port`."
  @spec clear(pos_integer()) :: :ok
  def clear(port) do
    Enum.each(Path.wildcard(Records.path(port) <> ".{board,writing}-*"), &File.rm/1)
  end
end
