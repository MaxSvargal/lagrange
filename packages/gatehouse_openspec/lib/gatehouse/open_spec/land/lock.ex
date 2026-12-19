defmodule Gatehouse.OpenSpec.Land.Lock do
  @moduledoc """
  The lander lock of `coding-loop/FR-155` (design D2): `lander.json` in the
  land directory, created with `:exclusive` so only one creator wins. It
  holds the lander's OS pid and that process's start time as `ps -o lstart=`
  prints it. A lock whose pid is not alive, or alive with another start
  time, is stale: a reader holding the takeover guard removes it while it
  is still the stale lock it read, then tries the exclusive create again,
  so of readers racing on a stale lock only one create succeeds
  (`coding-loop/FR-10395`). The
  lander rewrites the lock after each step (`heartbeat/3`) through a rename,
  so the file never goes missing while it is held.
  """
  @moduledoc tier: :internal

  @file_name "lander.json"
  @attempts 3
  # ⚠️ A lock file that exists but does not parse is taken as being written; past this age
  # it is a crashed writer's and stale.
  @unreadable_grace_s 5

  @doc "The lock's path in land directory `dir`."
  @spec path(Path.t()) :: Path.t()
  def path(dir), do: Path.join(dir, @file_name)

  @doc """
  Takes the lock in `dir` for this OS process: `{:ok, lock}`, or `{:busy,
  lock}` naming the live holder.
  """
  @spec take(Path.t()) :: {:ok, map()} | {:busy, map()}
  def take(dir) do
    File.mkdir_p!(dir)
    pid = System.pid()

    me = %{
      "pid" => pid,
      "started" => started(pid),
      "since" => now(),
      "heartbeat" => now(),
      "step" => "start"
    }

    take(dir, me, @attempts)
  end

  defp take(dir, me, left) do
    file = path(dir)

    case File.open(file, [:write, :exclusive]) do
      {:ok, io} ->
        IO.binwrite(io, JSON.encode!(me))
        File.close(io)
        {:ok, me}

      {:error, :eexist} ->
        with {:ok, text} <- File.read(file),
             held = decoded(text),
             true <- left > 0 and stale?(held, file) do
          grab(file, text)
          take(dir, me, left - 1)
        else
          {:error, _gone} when left > 0 -> take(dir, me, left - 1)
          _ -> {:busy, read(dir) || %{"pid" => "unknown"}}
        end
    end
  end

  # `coding-loop/FR-10395`: one taker at a time, holding `.takeover`, removes the lock, and
  # only while it is still the stale text it read; a crashed taker's guard ages out.
  defp grab(file, text) do
    guard = file <> ".takeover"

    case File.open(guard, [:write, :exclusive]) do
      {:ok, io} ->
        File.close(io)
        if File.read(file) == {:ok, text}, do: File.rm(file)
        File.rm(guard)

      {:error, _held} ->
        if stale?(nil, guard), do: File.rm(guard)
    end
  end

  @doc "The lock in `dir`, or nil when there is none or it does not parse."
  @spec read(Path.t()) :: map() | nil
  def read(dir) do
    case File.read(path(dir)) do
      {:ok, text} -> decoded(text)
      {:error, _} -> nil
    end
  end

  defp decoded(text) do
    case JSON.decode(text) do
      {:ok, %{} = lock} -> lock
      _ -> nil
    end
  end

  @doc "Whether `lock` names a live process with the start time it recorded."
  @spec live?(map() | nil) :: boolean()
  def live?(%{"pid" => pid, "started" => recorded}) when is_binary(pid) do
    case started(pid) do
      nil -> false
      ^recorded -> true
      _other -> false
    end
  end

  def live?(_), do: false

  defp stale?(nil, file) do
    case File.stat(file, time: :posix) do
      {:ok, %{mtime: mtime}} -> System.os_time(:second) - mtime > @unreadable_grace_s
      {:error, _} -> true
    end
  end

  defp stale?(lock, _file), do: not live?(lock)

  @doc "Rewrites the held lock `me` with `fields` and a new heartbeat."
  @spec heartbeat(Path.t(), map(), map()) :: map()
  def heartbeat(dir, me, fields) do
    lock = me |> Map.merge(fields) |> Map.put("heartbeat", now())
    Gatehouse.AtomicFile.write!(path(dir), JSON.encode!(lock))
    lock
  end

  @doc "Removes the lock in `dir` when `me` still holds it."
  @spec release(Path.t(), map()) :: :ok
  def release(dir, %{"pid" => pid, "started" => started}) do
    case read(dir) do
      %{"pid" => ^pid, "started" => ^started} ->
        File.rm(path(dir))
        :ok

      _ ->
        :ok
    end
  end

  @doc "The start time `ps -o lstart=` prints for OS pid `pid`, or nil when it is not alive."
  @spec started(String.t()) :: String.t() | nil
  def started(pid) do
    case System.cmd("ps", ["-o", "lstart=", "-p", pid], stderr_to_stdout: true) do
      {out, 0} ->
        case String.trim(out) do
          "" -> nil
          time -> time
        end

      _ ->
        nil
    end
  end

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
