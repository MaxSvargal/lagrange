defmodule Lagrange.Loop.Spawn do
  @moduledoc """
  Every child process the loop starts (`coding-loop/FR-10330`, `coding-loop/FR-10390`):
  the loop runtime's `MIX_BUILD_ROOT`, `MIX_BUILD_PATH`, `MIX_DEPS_PATH`,
  `MIX_LOCKFILE`, `MIX_OS_CONCURRENCY_LOCK`, `LAGRANGE_PATH` and the git
  variables that name a repository are unset unless the caller names one; the
  child runs in its own process group under a required deadline, and that group
  is killed when the deadline passes, when the caller exits or when the port
  closes; output is capped. The deadline's timer waits in steps of one second,
  so no waiting process outlives the command or a killed starter by more than
  one.
  """
  @moduledoc tier: :internal

  @extra ["LAGRANGE_PATH", "MIX_OS_CONCURRENCY_LOCK"]
  @max_output 16 * 1024 * 1024

  @wrapper ~S"""
  d=$1; shift
  exec 3<&0 4>&2 2>/dev/null
  set -m
  "$@" < /dev/null 2>&4 3<&- 4>&- &
  c=$!
  exec 4>&-
  to=
  stop() { kill -TERM -$c; (sleep 5; kill -KILL -$c) > /dev/null & }
  trap 'to=1; stop' USR1
  trap stop TERM
  (i=${d%.*}; while [ $i -gt 0 ]; do sleep 1; kill -0 $$ || exit; i=$((i-1)); done; sleep 0.${d#*.}; kill -USR1 $$) > /dev/null &
  t=$!
  (while read -r _ <&3; do :; done; kill -TERM -$c; sleep 5; kill -KILL -$c) > /dev/null &
  e=$!
  exec 3<&-
  s=
  while [ -z "$s" ]; do wait $c; r=$?; kill -0 $c || s=$r; done
  kill -KILL -$t -$e
  [ -n "$to" ] && exit 124
  exit $s
  """

  @doc "The variables a child never inherits unless its caller names them."
  @spec scrubbed() :: [String.t()]
  def scrubbed,
    do: Gatehouse.Worktrees.Add.unset() ++ @extra ++ Gatehouse.Tests.GitEnv.location()

  @doc """
  `env` with each `scrubbed/0` variable it does not name set to `nil` (unset);
  a name in `inherit` keeps the caller's value.
  """
  @spec env([{String.t(), String.t() | nil | false}], [String.t()]) ::
          [{String.t(), String.t() | nil}]
  def env(env \\ [], inherit \\ []) do
    env =
      Enum.map(env, fn {k, v} -> {k, v || nil} end) ++
        for(k <- inherit, v = Lagrange.Env.get(k), do: {k, v})

    named = Enum.map(env, &elem(&1, 0))

    env ++
      for({k, v} <- Lagrange.Env.child(), k not in named, k not in scrubbed(), do: {k, v}) ++
      for name <- scrubbed(), name not in named, do: {name, nil}
  end

  @doc """
  Runs `exe` as `System.cmd/3` does (`:cd`, `:env`, `:stderr_to_stdout`,
  `:into`), under `env/1`, killed with its process group after `:deadline`
  milliseconds (required; status 124) and keeping at most `:max_output` bytes
  (`:infinity` for a stream); `:inherit` as in `env/2`. A stream of text, as
  `IO.stream/2` gives, gets whole characters, an invalid byte replaced: the
  port cuts a character where its buffer ends, and that write ended the loop.
  """
  @spec cmd(String.t(), [String.t()], keyword()) :: {Collectable.t(), non_neg_integer()}
  def cmd(exe, args, opts) do
    port =
      open(exe, args,
        deadline: Keyword.fetch!(opts, :deadline),
        cd: opts[:cd],
        env: Keyword.get(opts, :env, []),
        inherit: Keyword.get(opts, :inherit, []),
        port:
          [:binary, :exit_status] ++
            if(opts[:stderr_to_stdout], do: [:stderr_to_stdout], else: [])
      )

    {acc, fun} = into(Keyword.get(opts, :into, ""))
    collect(port, acc, fun, Keyword.get(opts, :max_output, @max_output))
  end

  @doc """
  Opens a port on `exe` under `env/1` in its own process group, killed after
  `:deadline` milliseconds (required) or when the port closes; `:port` adds
  port settings (`:binary`, `:exit_status`, `{:line, n}`).
  """
  @spec open(String.t(), [String.t()], keyword()) :: port()
  def open(exe, args, opts) do
    deadline = Keyword.fetch!(opts, :deadline)
    path = find(exe) || :erlang.error(:enoent, [exe, args, opts])

    env =
      for {k, v} <- env(Keyword.get(opts, :env, []), Keyword.get(opts, :inherit, [])),
          do: {String.to_charlist(k), if(v, do: String.to_charlist(v), else: false)}

    Port.open(
      {:spawn_executable, find("bash")},
      [
        :hide,
        {:env, env},
        {:args, ["-c", @wrapper, "spawn", seconds(deadline), path | args]}
      ] ++
        if(opts[:cd], do: [{:cd, opts[:cd]}], else: []) ++ Keyword.get(opts, :port, [])
    )
  end

  @doc """
  Stops a port `open/3` started: its process group gets TERM, then KILL after
  5 s; the exit status once it arrives within `wait` milliseconds, else
  `:closed`. The port is closed either way.
  """
  @spec stop(port(), non_neg_integer()) :: non_neg_integer() | :closed
  def stop(port, wait \\ 10_000) do
    with {:os_pid, pid} <- Port.info(port, :os_pid),
         do: System.cmd("kill", ["-TERM", Integer.to_string(pid)], stderr_to_stdout: true)

    receive do
      {^port, {:exit_status, status}} -> status
    after
      wait -> :closed
    end
  after
    try do
      Port.close(port)
    rescue
      ArgumentError -> :ok
    end
  end

  defp find(exe) do
    path = Lagrange.Env.get("PATH", "")

    cond do
      Path.type(exe) == :absolute -> exe
      path == System.get_env("PATH", "") -> Gatehouse.Executable.find(exe)
      found = :os.find_executable(~c"#{exe}", ~c"#{path}") -> to_string(found)
      true -> nil
    end
  end

  defp seconds(ms) when is_integer(ms) and ms > 0,
    do: :erlang.float_to_binary(ms / 1000, decimals: 3)

  defp into(%IO.Stream{raw: false} = stream) do
    {acc, fun} = Collectable.into(stream)

    {{acc, ""},
     fn
       {acc, rest}, {:cont, data} ->
         data = rest <> data
         cut = byte_size(data) - unfinished(data)
         {fun.(acc, {:cont, chars(data, 0, cut)}), binary_part(data, cut, byte_size(data) - cut)}

       {acc, rest}, :done ->
         acc |> fun.({:cont, chars(rest, 0, byte_size(rest))}) |> fun.(:done)
     end}
  end

  defp into(collectable), do: Collectable.into(collectable)

  defp chars(data, from, size), do: data |> binary_part(from, size) |> String.replace_invalid()

  # how many bytes at the end begin a character the next chunk ends
  defp unfinished(data) do
    size = byte_size(data)

    Enum.find(1..min(3, size)//1, 0, fn n ->
      match?(
        {:incomplete, "", _},
        :unicode.characters_to_binary(binary_part(data, size, -n))
      )
    end)
  end

  defp collect(port, acc, fun, :infinity) do
    receive do
      {^port, {:data, data}} -> collect(port, fun.(acc, {:cont, data}), fun, :infinity)
      {^port, {:exit_status, status}} -> {fun.(acc, :done), status}
    end
  end

  defp collect(port, acc, fun, left) do
    receive do
      {^port, {:data, data}} when left >= byte_size(data) ->
        collect(port, fun.(acc, {:cont, data}), fun, left - byte_size(data))

      {^port, {:data, data}} when left > 0 ->
        acc = fun.(acc, {:cont, binary_part(data, 0, left)})
        collect(port, fun.(acc, {:cont, "\n[output capped]\n"}), fun, 0)

      {^port, {:data, _data}} ->
        collect(port, acc, fun, 0)

      {^port, {:exit_status, status}} ->
        {fun.(acc, :done), status}
    end
  end
end
