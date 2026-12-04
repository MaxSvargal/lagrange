defmodule Gatehouse.Verdicts do
  @moduledoc """
  The verdict record (`testing/FR-1033`, `testing/FR-1034`): one JSON line
  per gate verdict, keyed by the tree hash it judged, appended to
  `gatehouse/verdicts.jsonl` under the checkout's common git directory, which
  every worktree shares and nothing commits. A row holds `tree`, `gate`
  (`precommit`, `handback` or `openspec.check`), `status` (`ok`,
  `failed`, `inconclusive` when only the environment failed, or, for a
  hand-back, `pending-heavy` with its `pending` commands), `commit`, `at` and `failed`, each failed step with its first
  finding; an `openspec.check` row adds `base`, the fork commit it read
  the diff from, `actor` and `source`, the check build
  (`testing/FR-1172`); a `precommit` row adds `base`, the ref it compared
  against, `base_source`, where that ref came from (`testing/FR-1215`), and
  `selected`, the test files it selected over all of them, `N/M`
  (`testing/FR-1594`).
  The last row of a tree and gate is its verdict,
  so a rebase or an amend that keeps the tree keeps it; an `inconclusive`
  row is no verdict, and the one before it stands.
  """
  @moduledoc tier: :public

  @type verdict :: %{String.t() => term()}

  @doc "The record's absolute path for the checkout at `root`, or nil outside git."
  @spec path(Path.t()) :: Path.t() | nil
  def path(root) do
    case System.cmd("git", ~w(rev-parse --git-common-dir), cd: root, stderr_to_stdout: true) do
      {dir, 0} ->
        Path.join([Path.expand(String.trim(dir), root), "gatehouse", "verdicts.jsonl"])

      _ ->
        nil
    end
  end

  @doc """
  Appends `verdict` (`tree`, `gate`, `status`, and optionally `commit` and
  `failed`, a list of `%{"step" => name, "finding" => text}`) with the time.
  """
  @spec record(Path.t(), map()) :: :ok | {:error, term()}
  def record(root, verdict) do
    row =
      verdict
      |> Map.new(fn {key, value} -> {to_string(key), value} end)
      |> Map.put_new("failed", [])
      |> Map.put("at", DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601())

    with path when is_binary(path) <- path(root) || {:error, :not_git},
         :ok <- File.mkdir_p(Path.dirname(path)) do
      File.write(path, JSON.encode!(row) <> "\n", [:append])
    end
  end

  @doc "Every row of the record, oldest first; `[]` when there is none."
  @spec all(Path.t()) :: [verdict()]
  def all(root) do
    with path when is_binary(path) <- path(root),
         {:ok, text} <- File.read(path) do
      for line <- String.split(text, "\n", trim: true),
          {:ok, row} <- [JSON.decode(line)],
          do: row
    else
      _ -> []
    end
  end

  @doc "The last verdict on `tree`, of `gate` when given, skipping `inconclusive` rows; nil when none is recorded."
  @spec fetch(Path.t(), String.t(), String.t() | nil) :: verdict() | nil
  def fetch(root, tree, gate \\ nil) do
    root
    |> all()
    |> Enum.filter(
      &(&1["tree"] == tree and (gate == nil or &1["gate"] == gate) and
          &1["status"] != "inconclusive")
    )
    |> List.last()
  end

  @doc "A verdict as lines: the gate, the status and each failed step with its first finding."
  @spec describe(verdict()) :: String.t()
  def describe(verdict) do
    head = "#{verdict["gate"]}: #{verdict["status"]} on tree #{verdict["tree"]}"

    Enum.map_join([head | Enum.map(verdict["failed"] || [], &failed_line/1)], "\n", & &1)
  end

  defp failed_line(%{"step" => step, "finding" => finding}), do: "  #{step}: #{finding}"
end
