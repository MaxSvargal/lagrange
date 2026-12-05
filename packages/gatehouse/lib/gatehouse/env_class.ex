defmodule Gatehouse.EnvClass do
  @moduledoc """
  The closed list of environment classes a gate reruns a failed unit for,
  once (`testing/FR-1615`), and the stream of those reruns:
  `gatehouse/gate_env.jsonl` under the checkout's common git directory, one
  row per rerun naming the class, step, slice, log line and attempt. Any
  other failure is final.
  """
  @moduledoc tier: :internal

  @classes ~w(oom_137 port_bind pg_connections_53300 pg_deadlock_40P01 load_timeout)
  @tail 200

  @type class :: String.t()
  @type row :: %{String.t() => term()}

  @doc "The classes, in the order a log is matched against them."
  @spec classes() :: [class()]
  def classes, do: @classes

  @doc """
  The class of a failed unit by the tail of its `log` and its exit
  `status:`, with the matching line, or nil. `loaded:` (a function, true
  while the host's load is over the admission line) decides a timeout's
  class; without it a timeout is final.
  """
  @spec classify(String.t(), keyword()) :: {class(), String.t()} | nil
  def classify(log, opts \\ []) do
    lines = log |> String.split("\n") |> Enum.take(-@tail)
    status = opts[:status]

    Enum.find_value(@classes, fn class ->
      case match(class, lines, status, opts) do
        nil -> nil
        line -> {class, String.slice(String.trim(line), 0, 200)}
      end
    end)
  end

  defp match("oom_137", lines, status, _opts) do
    cond do
      find(lines, ~r/over its ceiling of \d+ MB \(GATEHOUSE_VM_CEILING\)/) -> nil
      line = find(lines, ~r/^\s*Killed\s*$|exit status 137|status 137\b/) -> line
      status == 137 -> "exit status 137"
      true -> nil
    end
  end

  defp match("port_bind", lines, _status, _opts) do
    if Enum.any?(lines, &(&1 =~ ~r/docker/i)), do: find(lines, ~r/address already in use/i)
  end

  defp match("pg_connections_53300", lines, _status, _opts),
    do: find(lines, ~r/\b53300\b|too many connections|too_many_connections/i)

  defp match("pg_deadlock_40P01", lines, _status, _opts),
    do: find(lines, ~r/\b40P01\b|deadlock detected/i)

  defp match("load_timeout", lines, _status, opts) do
    loaded = opts[:loaded] || fn -> false end
    line = find(lines, ~r/ExUnit\.TimeoutError|timed out after \d+ ?ms/)
    if line && loaded.(), do: line
  end

  defp find(lines, regex), do: Enum.find(lines, &(&1 =~ regex))

  @doc """
  Reruns a failed unit once when its log has a class: `rerun` gives the
  rerun's `{status, log}`. Returns `status` unchanged for a passed or
  unclassed unit (`rerun` is not called), 0 when the rerun passed,
  `{:env, class, status}` when it failed with the same class, and the
  rerun's status otherwise. Each rerun's row goes to `record:` (default
  the stream of `root:`), with `step:` and `slice:`; `loaded:` as in
  `classify/2`. A `{:fails_alone, status, tests}` unit is rerun only when
  every failure in `log`, its alone reruns' log, has a class, and keeps
  that status unless the rerun passed or failed with the same class.
  """
  @spec retry(term(), String.t(), (-> {integer(), String.t()}), keyword()) ::
          term() | {:env, class(), integer()}
  def retry(status, log, rerun, opts) when is_integer(status) and status != 0 do
    case classify(log, Keyword.put(opts, :status, status)) do
      nil ->
        status

      {class, line} ->
        row = %{
          "class" => class,
          "step" => to_string(opts[:step] || "test"),
          "slice" => to_string(opts[:slice] || ""),
          "line" => line,
          "attempt" => 1
        }

        (opts[:record] || (&record(opts[:root] || Gatehouse.Config.root(), &1))).(row)
        rerun_status(class, rerun.(), opts)
    end
  end

  def retry({:fails_alone, red, _tests} = status, log, rerun, opts) do
    if all_classed?(log, opts) do
      case retry(red, log, rerun, opts) do
        0 -> 0
        {:env, _class, _status} = env -> env
        _ -> status
      end
    else
      status
    end
  end

  def retry(status, _log, _rerun, _opts), do: status

  defp all_classed?(log, opts) do
    opts = Keyword.delete(opts, :status)

    case log |> String.split(~r/^\s*\d+\) /m) |> tl() do
      [] -> false
      failures -> Enum.all?(failures, &classify(&1, opts))
    end
  end

  defp rerun_status(_class, {0, _log}, _opts), do: 0

  defp rerun_status(class, {status, log}, opts) do
    case classify(log, Keyword.put(opts, :status, status)) do
      {^class, _line} -> {:env, class, status}
      _ -> status
    end
  end

  @doc "The stream's absolute path for the checkout at `root`, or nil outside git."
  @spec path(Path.t()) :: Path.t() | nil
  def path(root) do
    case System.cmd("git", ~w(rev-parse --git-common-dir), cd: root, stderr_to_stdout: true) do
      {dir, 0} -> Path.join([Path.expand(String.trim(dir), root), "gatehouse", "gate_env.jsonl"])
      _ -> nil
    end
  rescue
    _ -> nil
  end

  @doc "Appends `row` with the time to the stream of `root`; a stream that cannot be written is skipped."
  @spec record(Path.t(), row()) :: :ok
  def record(root, row) do
    with path when is_binary(path) <- path(root),
         :ok <- File.mkdir_p(Path.dirname(path)) do
      time = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
      File.write(path, JSON.encode!(Map.put(row, "time", time)) <> "\n", [:append])
    end

    :ok
  end

  @doc "The rows of the stream at `path`, oldest first; `[]` when there is none."
  @spec read(Path.t() | nil) :: [row()]
  def read(nil), do: []

  def read(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            {:ok, %{} = row} <- [JSON.decode(line)],
            do: row

      {:error, _} ->
        []
    end
  end
end
