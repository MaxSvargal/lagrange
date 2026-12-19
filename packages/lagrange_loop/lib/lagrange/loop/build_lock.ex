defmodule Lagrange.Loop.BuildLock do
  @moduledoc """
  The holder of a checkout's Mix build lock, read the way Mix records it,
  and the report a command prints while it waits on that lock
  (`coding-loop/FR-509`): the holder's OS pid and command line within 10
  seconds of the wait, then every 60 seconds.
  """
  @moduledoc tier: :internal

  @first 1_000
  @poll 1_000
  @repeat 60_000

  @doc """
  The OS pid and command line of the live process, other than this one,
  that holds Mix's lock on `key` (a build path), or nil.
  """
  @spec holder(Path.t()) :: {String.t(), String.t()} | nil
  def holder(key) do
    dir = dir(key)
    me = System.pid()

    case File.ls(dir) do
      {:ok, names} ->
        names
        |> Enum.filter(&String.starts_with?(&1, "lock_"))
        |> Enum.sort_by(&(&1 |> String.replace_prefix("lock_", "") |> Integer.parse()))
        |> Enum.find_value(fn name ->
          with {:ok, {port, pid}} when port != 0 and pid != me <- owner(Path.join(dir, name)),
               {:ok, command} <- command(pid) do
            {pid, command}
          else
            _ -> nil
          end
        end)

      {:error, _} ->
        nil
    end
  end

  @doc """
  Runs `fun`, printing through `:say` (default the Mix shell's stderr, so
  `--json` output stays parseable) the holder of
  the lock on `key` once `fun` has waited a second while another process
  holds it, then every `:repeat` milliseconds (default 60 s) while it still
  waits. Returns what `fun` returns.
  """
  @spec report(Path.t(), (-> result), keyword()) :: result when result: term()
  def report(key, fun, opts \\ []) do
    shell = Mix.shell()
    say = Keyword.get(opts, :say, &shell.error/1)
    every = Keyword.get(opts, :repeat, @repeat)
    reporter = Task.async(fn -> watch(key, say, every, @first, nil) end)

    try do
      fun.()
    after
      Task.shutdown(reporter, :brutal_kill)
    end
  end

  defp watch(key, say, every, wait, last) do
    receive do
    after
      wait -> :ok
    end

    now = System.monotonic_time(:millisecond)

    last =
      case holder(key) do
        {pid, command} when is_nil(last) or now - last >= every ->
          say.("waiting for the build lock of #{key}, held by process #{pid}: #{command}")
          now

        _ ->
          last
      end

    watch(key, say, every, @poll, last)
  end

  defp dir(key) do
    hash = Base.url_encode64(:erlang.md5(key), padding: false)
    Path.join([System.tmp_dir!(), "mix_lock_user#{Mix.Utils.detect_user_id!()}", hash])
  end

  # A lock file: a switch byte, then two copies of the owner, each a 32-bit
  # port, a padding length, the padding and the OS pid; the byte names the
  # live copy. Port 0 is a released lock.
  defp owner(path) do
    with {:ok, <<switch, rest::binary>>} <- File.read(path),
         size = div(byte_size(rest), 2),
         <<one::binary-size(^size), two::binary-size(^size)>> <- rest,
         <<port::32, pad::8, _::binary-size(pad), pid::binary>> <-
           if(switch == 0, do: one, else: two) do
      {:ok, {port, pid}}
    else
      _ -> :error
    end
  end

  defp command(pid) do
    case Lagrange.Loop.Spawn.cmd("ps", ["-ww", "-o", "command=", "-p", pid],
           stderr_to_stdout: true,
           deadline: 10_000
         ) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end
end
