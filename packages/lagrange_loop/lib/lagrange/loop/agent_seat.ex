defmodule Lagrange.Loop.AgentSeat do
  @moduledoc """
  The host's one agent session scheduler (`coding-loop/FR-1954`): a seat
  store directory every headless agent CLI session takes a seat from before
  it starts. The store's `limit` file holds the seat count and the loops'
  reserved share (`4 0.25`); a store with no `limit` seats nothing and every
  session starts unseated. A seat is the file `seat-N`, created exclusively,
  holding `WORKLOAD PID USER UNIT CWD`; a seat whose process is gone is free.
  The first `ceil(seats * reserved)` seats are the loops' alone. While the
  file `refused` exists no workload is seated, and while a loop turn waits
  (`wait-loop-PID`) no other workload is. The shell command
  `lagrange-agent-seat WORKLOAD -- CLI ARGS` keeps the same layout.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.TurnSlots

  @poll 2_000

  @doc "The seat count and reserved share of the store `dir`, or `nil` when it seats nothing."
  @spec limit(Path.t() | nil) :: {pos_integer(), float()} | nil
  def limit(nil), do: nil

  def limit(dir) do
    with {:ok, text} <- File.read(Path.join(dir, "limit")),
         [seats, share | _] <- String.split(text),
         {seats, ""} when seats > 0 <- Integer.parse(seats),
         {share, ""} <- Float.parse(share) do
      {seats, share}
    else
      _ -> nil
    end
  end

  @doc "Writes the seat count and reserved share of the store `dir`."
  @spec configure(Path.t(), pos_integer(), number()) :: :ok
  def configure(dir, seats, share) do
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "limit"), "#{seats} #{share * 1.0}\n")
  end

  @doc """
  Takes a seat for `workload` without waiting: `{:ok, path}`, `:unseated`
  when the store seats nothing, or `:wait`.
  """
  @spec take(Path.t() | nil, String.t(), keyword()) :: {:ok, Path.t()} | :unseated | :wait
  def take(dir, workload, opts \\ []) do
    case limit(dir) do
      nil ->
        :unseated

      {seats, share} ->
        cond do
          refused?(dir) -> :wait
          workload != "loop" and loop_waiting?(dir) -> :wait
          true -> claim(dir, workload, first(workload, seats, share)..(seats - 1)//1, opts)
        end
    end
  end

  @doc """
  Takes a loop seat, waiting while every seat a loop may take is held: the
  seat's path, or `nil` when the store seats nothing. `:sleep` is the test
  seam.
  """
  @spec seat(Path.t() | nil, Path.t(), keyword()) :: Path.t() | nil
  def seat(dir, cwd, opts \\ []) do
    case take(dir, "loop", cwd: cwd) do
      {:ok, path} ->
        path

      :unseated ->
        nil

      :wait ->
        waiter = Path.join(dir, "wait-loop-#{System.pid()}-#{System.unique_integer([:positive])}")
        File.write!(waiter, System.pid())

        try do
          wait(dir, cwd, opts)
        after
          File.rm(waiter)
        end
    end
  end

  defp wait(dir, cwd, opts) do
    Keyword.get(opts, :sleep, &Process.sleep/1).(@poll)

    case take(dir, "loop", cwd: cwd) do
      {:ok, path} -> path
      :unseated -> nil
      :wait -> wait(dir, cwd, opts)
    end
  end

  @doc "Gives a seat back."
  @spec give(Path.t() | nil) :: :ok
  def give(nil), do: :ok

  def give(path) do
    File.rm(path)
    :ok
  end

  @doc "Stops every new seat after a CLI refusal, until `accept/1`."
  @spec refuse(Path.t() | nil) :: :ok
  def refuse(nil), do: :ok

  def refuse(dir) do
    if limit(dir), do: File.write!(Path.join(dir, "refused"), now())
    :ok
  end

  @doc "Seats sessions again once a probe was accepted."
  @spec accept(Path.t() | nil) :: :ok
  def accept(nil), do: :ok

  def accept(dir) do
    File.rm(Path.join(dir, "refused"))
    :ok
  end

  @doc "Whether a CLI refusal stopped new seats in `dir`."
  @spec refused?(Path.t() | nil) :: boolean()
  def refused?(nil), do: false
  def refused?(dir), do: limit(dir) != nil and File.exists?(Path.join(dir, "refused"))

  @doc "The live seats of `dir`, each `%{workload, pid, cwd}`."
  @spec seated(Path.t()) :: [map()]
  def seated(dir) do
    for path <- Path.wildcard(Path.join(dir, "seat-*")),
        %{} = seat <- [read(path)],
        not free?(path, seat),
        do: seat
  end

  defp loop_waiting?(dir) do
    dir
    |> Path.join("wait-loop-*")
    |> Path.wildcard()
    |> Enum.any?(fn waiter ->
      case File.read(waiter) do
        {:ok, pid} -> TurnSlots.os_alive?(String.trim(pid))
        _ -> false
      end
    end)
  end

  defp first("loop", _seats, _share), do: 0
  defp first(_workload, seats, share), do: min(seats, ceil(seats * share))

  defp claim(dir, workload, range, opts) do
    body =
      Enum.join(
        [workload, System.pid(), System.get_env("USER", "-"), "-", Keyword.get(opts, :cwd, "-")],
        " "
      )

    Enum.find_value(range, :wait, fn n ->
      path = Path.join(dir, "seat-#{n}")
      if create(path, body) or (stale?(path) and create(path, body)), do: {:ok, path}
    end)
  end

  defp create(path, body) do
    case File.open(path, [:write, :exclusive]) do
      {:ok, io} ->
        IO.write(io, body)
        File.close(io)
        true

      {:error, _} ->
        false
    end
  end

  defp stale?(path) do
    case read(path) do
      %{} = seat -> free?(path, seat) and File.rm(path) == :ok
      nil -> false
    end
  end

  defp free?(_path, %{pid: pid}), do: not TurnSlots.os_alive?(pid)

  defp read(path) do
    case File.read(path) do
      {:ok, text} ->
        case String.split(text, " ", parts: 5) do
          [workload, pid | rest] -> %{workload: workload, pid: pid, cwd: List.last(rest)}
          _ -> nil
        end

      _ ->
        nil
    end
  end

  defp now, do: DateTime.utc_now() |> DateTime.to_iso8601()
end
