defmodule Lagrange.Loop.TurnSlots do
  @moduledoc """
  The machine's limit of coder turns at once (`coding-loop/FR-012`), with
  the limit the host profile or `loop: [lanes:]` gives (`coding-loop/FR-140`):
  one file per running turn under the profile's `root`, created
  exclusively and naming its owner, so loops in other processes on the
  same machine see it. A slot whose owner is gone is free, and so is one
  that names no owner (its writer died before writing) once it is older
  than 1 s; a free slot is moved aside and checked again before it is
  deleted, so a slot taken meanwhile is put back. `take_one/1` holds one
  named file the same way (`coding-loop/FR-260`).
  """
  @moduledoc tier: :internal

  @poll 250
  @unwritten 1

  @doc """
  Runs `fun` once fewer than `lanes` turns hold a slot in `dir`, calling
  `waiting` once when it has to wait; `nil` lanes is no limit. The slot
  is freed when `fun` returns or raises, never before.
  """
  @spec hold(Path.t(), pos_integer() | nil, (-> any()), (-> any())) :: any()
  def hold(_dir, nil, fun, _waiting), do: fun.()

  def hold(dir, lanes, fun, waiting) do
    slot = acquire(dir, lanes, waiting, false)

    try do
      fun.()
    after
      File.rm(slot)
    end
  end

  defp acquire(dir, lanes, waiting, waited?) do
    case take(dir, lanes) do
      nil ->
        unless waited?, do: waiting.()
        Process.sleep(@poll)
        acquire(dir, lanes, waiting, true)

      slot ->
        slot
    end
  end

  @doc """
  Takes a slot in `dir` when fewer than `limit` turns hold one, without
  waiting: the slot's path, or `nil` when all are taken. A `nil` limit
  always takes one.
  """
  @spec take(Path.t(), pos_integer() | nil) :: Path.t() | nil
  def take(dir, nil) do
    File.mkdir_p!(dir)
    claim(Path.join(dir, "slot-#{System.pid()}-#{System.unique_integer([:positive])}"))
  end

  def take(dir, limit) do
    File.mkdir_p!(dir)

    if count(dir) < limit,
      do: Enum.find_value(0..(limit - 1), &claim(Path.join(dir, "slot-#{&1}")))
  end

  @doc false
  @spec take_one(Path.t()) :: Path.t() | nil
  def take_one(path) do
    File.mkdir_p!(Path.dirname(path))
    claim(path) || if(stale?(path) and freed?(path), do: claim(path))
  end

  @doc false
  @spec held?(Path.t()) :: boolean()
  def held?(path), do: File.exists?(path) and not stale?(path)

  @doc "How many live turns hold a slot in `dir`."
  @spec count(Path.t()) :: non_neg_integer()
  def count(dir), do: length(live(dir))

  defp live(dir) do
    dir
    |> Path.join("slot-*")
    |> Path.wildcard()
    |> Enum.reject(&(stale?(&1) and freed?(&1)))
  end

  defp freed?(path) do
    aside = Path.join(Path.dirname(path), ".stale-#{System.pid()}-#{unique()}")

    cond do
      File.rename(path, aside) != :ok -> true
      stale?(aside) -> File.rm(aside) == :ok
      File.ln(aside, path) == :ok -> File.rm(aside) != :ok
      true -> File.rename(aside, Path.join(Path.dirname(path), "slot-r#{unique()}")) != :ok
    end
  end

  defp unique, do: System.unique_integer([:positive])

  defp claim(path) do
    case File.open(path, [:write, :exclusive]) do
      {:ok, io} ->
        IO.write(io, "#{System.pid()} #{:erlang.pid_to_list(self())}")
        File.close(io)
        path

      {:error, _} ->
        nil
    end
  end

  defp stale?(path) do
    with {:ok, body} <- File.read(path),
         [os_pid, pid] <- String.split(body, " ", parts: 2),
         {:ok, pid} <- parse_pid(pid) do
      if os_pid == System.pid(),
        do: not Process.alive?(pid),
        else: not os_alive?(os_pid)
    else
      {:error, :enoent} -> false
      _ -> old?(path)
    end
  end

  defp parse_pid(text) do
    {:ok, :erlang.list_to_pid(String.to_charlist(text))}
  rescue
    ArgumentError -> :error
  end

  defp old?(path) do
    case File.stat(path, time: :posix) do
      {:ok, %{mtime: mtime}} -> System.os_time(:second) - mtime > @unwritten
      _ -> false
    end
  end

  @doc false
  @spec os_alive?(String.t()) :: boolean()
  def os_alive?(os_pid) do
    kill =
      :os.find_executable(~c"kill", String.to_charlist(Lagrange.Env.get("PATH", ""))) || ~c"kill"

    match?({_, 0}, System.cmd(to_string(kill), ["-0", os_pid], stderr_to_stdout: true))
  end
end
