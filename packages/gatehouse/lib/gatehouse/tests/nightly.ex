defmodule Gatehouse.Tests.Nightly do
  @moduledoc """
  The base's newest nightly proof as a suite step reads it (`testing/FR-1496`):
  the `lagrange-green-full` record of the mirror `origin` names, `SHA` and
  `failed LOG`, and the test files the log's `failed test files:` lines name.
  A branch's failed test file that the record failed too, and whose closure
  the branch's diff from the base leaves alone, is a base finding. A record
  older than the base's tip by more than a day, one that cannot be read, or a
  checkout at the base's tip names none.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Tests.Closure

  @line "failed test files: "
  @max_age 86_400

  @doc "The line a red suite step prints naming its failed test files."
  @spec files_line([Path.t()]) :: String.t()
  def files_line(files), do: @line <> Enum.join(files, ", ")

  @doc "The test files the `files_line/1` lines in `text` name."
  @spec files_in(String.t()) :: [Path.t()]
  def files_in(text) do
    for [_, list] <- Regex.scan(~r/#{@line}(.+)$/m, text),
        file <- String.split(list, ",", trim: true),
        file = String.trim(file),
        file != "",
        uniq: true,
        do: file
  end

  @doc """
  `{%{sha: sha, log: log}, findings}`, the record and the members of `failed`
  (repository-relative test files) that are base findings, or `nil` when
  there are none. `:base` names the base, else `Gatehouse.Base.ref/1`.
  """
  @spec base_findings(Path.t(), [Path.t()], keyword()) :: {map(), [Path.t()]} | nil
  def base_findings(_root, [], _opts), do: nil

  def base_findings(root, failed, opts) do
    base = Keyword.get_lazy(opts, :base, fn -> Gatehouse.Base.ref(root) end)

    with {:ok, record} <- record(root, base),
         shared when shared != [] <- Enum.filter(failed, &(&1 in record.files)),
         {:ok, changes} <- Gatehouse.Base.changes(root, base),
         changed = MapSet.new(changes, &elem(&1, 1)),
         graph = Closure.build(root),
         [_ | _] = findings <-
           Enum.filter(shared, &MapSet.disjoint?(Closure.closure_in(graph, &1), changed)) do
      {Map.delete(record, :files), findings}
    else
      _none -> nil
    end
  end

  defp record(root, base) do
    with {:ok, head} <- git(root, ["rev-parse", "HEAD"]),
         {:ok, tip} <- git(root, ["rev-parse", "--verify", "-q", base <> "^{commit}"]),
         true <- head != tip,
         {:ok, at} <- git(root, ["log", "-1", "--format=%ct", tip]),
         {:ok, origin} <- git(root, ["remote", "get-url", "origin"]),
         path = Path.join(Path.expand(origin, root), "lagrange-green-full"),
         {:ok, %File.Stat{mtime: written}} <- File.stat(path, time: :posix),
         true <- String.to_integer(at) - written <= @max_age,
         {:ok, text} <- File.read(path),
         [sha, "failed " <> log] <- text |> String.trim() |> String.split("\t", parts: 2),
         {:ok, log_text} <- File.read(log) do
      {:ok, %{sha: sha, log: log, files: files_in(log_text)}}
    end
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, out}
    end
  end
end
