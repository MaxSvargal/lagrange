defmodule Gatehouse.HeavyRun.Arrival do
  @moduledoc """
  The order a run began to wait for a seat in (`testing/FR-1277`). A run
  takes a ticket, a file named for its arrival time and OS pid in the
  account's state directory, before its first try for a seat, and tries only
  while no older ticket of a live process is left. A ticket whose process is
  gone is dropped by the next run that meets it, so a dead waiter holds up no
  one. The seat itself stays the kernel's: the run that is first still binds
  the seat port, so a holder's death frees it at once.

  Where the directory cannot be written, a run says so once and retries for
  the seat unordered, so a gate is never refused over its ordering.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun
  alias Gatehouse.HeavyRun.{Queue, Records}

  @type ticket :: %{dir: Path.t(), name: String.t()} | :unordered | nil

  @doc "Where the tickets of this machine's seats are."
  @spec dir() :: Path.t()
  def dir, do: Path.join(Records.state_dir(), "gatehouse/arrivals-#{HeavyRun.port()}")

  @doc "Takes a ticket for `label`, now."
  @spec join(String.t()) :: ticket()
  def join(label) do
    dir = dir()
    name = "#{System.os_time(:microsecond)}-#{System.pid()}"

    case write(dir, name, label) do
      :ok ->
        %{dir: dir, name: name}

      {:error, reason} ->
        IO.puts(
          :stderr,
          "heavy run: cannot order waiters in #{dir} (#{:file.format_error(reason)}); " <>
            "#{label} retries for the seat unordered"
        )

        :unordered
    end
  end

  # The directory goes with its last ticket, so a concurrent removal may
  # take it between its creation and the write: once more.
  defp write(dir, name, label, again \\ true) do
    with :ok <- File.mkdir_p(dir),
         :ok <- File.write(Path.join(dir, name), label) do
      :ok
    else
      {:error, :enoent} when again -> write(dir, name, label, false)
      error -> error
    end
  end

  @doc """
  Whether no live process holds an older ticket than `ticket` and the head of
  the machine's queue (`Gatehouse.HeavyRun.Queue.head_enqueued/0`) was not
  enqueued before it: a gate run and a queued run wait in one order
  (`testing/FR-1449`).
  """
  @spec first?(ticket()) :: boolean()
  def first?(none) when none in [nil, :unordered], do: true

  def first?(%{dir: dir, name: name}) do
    {older, _} = dir |> names() |> Enum.split_while(&(&1 != name))

    not (older |> Enum.map(&live(dir, &1)) |> Enum.any?()) and
      not queued_before?(arrived(name))
  end

  defp queued_before?(at) do
    case Queue.head_enqueued() do
      nil -> false
      enqueued -> enqueued < at
    end
  end

  @doc """
  The label of the oldest live ticket taken before `since` (Unix
  microseconds), nil when none: a queued run enqueued at `since` waits for
  it (`testing/FR-1449`).
  """
  @spec before(integer()) :: String.t() | nil
  def before(since) do
    dir = dir()

    dir
    |> names()
    |> Enum.take_while(&(arrived(&1) < since))
    |> Enum.find_value(fn name ->
      if live(dir, name) do
        case File.read(Path.join(dir, name)) do
          {:ok, label} -> label
          {:error, _} -> "a gate run"
        end
      end
    end)
  end

  defp arrived(name), do: elem(key(name), 0)

  @doc "Whether a live process holds a ticket now: a run waits for a seat."
  @spec waiting?() :: boolean()
  def waiting? do
    dir = dir()
    dir |> names() |> Enum.any?(&live(dir, &1))
  end

  defp live(dir, name) do
    alive = alive?(name)
    unless alive, do: File.rm(Path.join(dir, name))
    alive
  end

  @doc "Gives the ticket up: once its run has a seat or stopped waiting."
  @spec leave(ticket() | nil) :: :ok
  def leave(%{dir: dir, name: name}) do
    File.rm(Path.join(dir, name))
    File.rmdir(dir)
    :ok
  end

  def leave(_none), do: :ok

  defp names(dir) do
    case File.ls(dir) do
      {:ok, names} -> names |> Enum.filter(&(&1 =~ ~r/^\d+-\d+$/)) |> Enum.sort_by(&key/1)
      {:error, _} -> []
    end
  end

  defp key(name) do
    [time, pid] = String.split(name, "-", parts: 2)
    {String.to_integer(time), String.to_integer(pid)}
  end

  defp alive?(name) do
    [_time, pid] = String.split(name, "-", parts: 2)

    case System.cmd("ps", ["-o", "stat=", "-p", pid], stderr_to_stdout: true) do
      {state, 0} -> not String.starts_with?(String.trim(state), "Z")
      _ -> false
    end
  end
end
