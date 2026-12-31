defmodule Gatehouse.Verdicts do
  @moduledoc """
  The verdict record (`testing/FR-1033`, `testing/FR-1034`): one JSON line
  per gate verdict, keyed by the tree hash it judged, appended to
  `gatehouse/verdicts.jsonl` under the checkout's common git directory, which
  every worktree shares and nothing commits. A row holds `tree`, `gate`
  (`precommit`, `handback`, `handback-cheap` or `openspec.check`), `status` (`ok`,
  `failed`, `inconclusive` when only the environment failed, or, for a
  hand-back, `pending-heavy` with its `pending` commands), `commit`, `at` and `failed`, each failed step with its first
  finding; an `openspec.check` row adds `base`, the fork commit it read
  the diff from, a `handback-cheap` row the commit it merged; `actor` and `source`, the check build
  (`testing/FR-1172`); a `precommit` row adds `base`, the ref it compared
  against, `base_source`, where that ref came from (`testing/FR-1215`), `fork`, the
  `Gatehouse.Base.inputs/1` it judged and a reader's must match (`coding-loop/FR-10399`), and
  `selected`, the test files it selected over all of them, `N/M`
  (`testing/FR-1594`). `steal` is the percent of the host's CPU time the
  provider took over the last ten minutes (`testing/FR-12272`), left out of a
  row that names the `seat` the gate ran on.
  The last row of a tree and gate is its verdict,
  so a rebase or an amend that keeps the tree keeps it; an `inconclusive`
  row is no verdict, and the one before it stands. A row's `inputs` is the
  digest of what outside the tree decides it (`gates/FR-1594`); a row whose
  `inputs` differs from the reader's is no verdict, and one without
  `inputs` stands.
  """
  @moduledoc tier: :public

  alias Gatehouse.{Config, StepKey}

  @type verdict :: %{String.t() => term()}

  @judging ~w(GATEHOUSE_ALL GATEHOUSE_CLOSURE GATEHOUSE_DEFERRED GATEHOUSE_FLAKE_BUDGET
              GATEHOUSE_TIERS GATEHOUSE_TIME_BUDGET GATEHOUSE_WARNS_AHEAD)
  @own Path.expand("../..", __DIR__)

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
  `failed`, a list of `%{"step" => name, "finding" => text}`) with the time
  and the `inputs/2` of its tree.
  """
  @spec record(Path.t(), map()) :: :ok | {:error, term()}
  def record(root, verdict) do
    row =
      verdict
      |> Map.new(fn {key, value} -> {to_string(key), value} end)
      |> Map.put_new("failed", [])
      |> then(&Map.put_new_lazy(&1, "inputs", fn -> inputs(root, &1["tree"]) end))
      |> then(
        &if(&1["gate"] == "precommit",
          do: Map.put_new_lazy(&1, "fork", fn -> fork(root) end),
          else: &1
        )
      )
      |> steal()
      |> Map.put("at", DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601())

    with path when is_binary(path) <- path(root) || {:error, :not_git},
         :ok <- File.mkdir_p(Path.dirname(path)) do
      File.write(path, JSON.encode!(row) <> "\n", [:append])
    end
  end

  defp steal(%{"seat" => _} = row), do: row

  defp steal(row) do
    case Gatehouse.Steal.recent(Gatehouse.Steal.note()) do
      nil -> row
      percent -> Map.put(row, "steal", percent)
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

  @doc """
  The last verdict on `tree`, of `gate` when given, skipping `inconclusive`
  rows; nil when none is recorded or its `inputs` is not `inputs/2` here.
  """
  @spec fetch(Path.t(), String.t(), String.t() | nil) :: verdict() | nil
  def fetch(root, tree, gate \\ nil) do
    root
    |> all()
    |> Enum.filter(
      &(&1["tree"] == tree and (gate == nil or &1["gate"] == gate) and
          &1["status"] != "inconclusive")
    )
    |> List.last()
    |> case do
      %{"inputs" => inputs} = row -> if inputs == inputs(root, tree), do: row
      row -> row
    end
    |> case do
      %{"gate" => "precommit", "fork" => fork} = row -> if fork == fork(root), do: row
      row -> row
    end
  end

  # A precommit judges the diff from the base's fork: its verdict holds for that fork only.
  defp fork(root), do: Gatehouse.Base.inputs(root)

  @doc """
  The digest of what outside `tree` decides its verdict at `root`
  (`gates/FR-1594`): the checkout's `mix.lock`, the evaluated settings, the
  `:gatehouse` code when its source is not in `tree`, the Elixir and OTP
  releases and the knobs that change what a gate judges.
  """
  @spec inputs(Path.t(), String.t() | nil) :: String.t()
  def inputs(root, tree) do
    lock =
      case File.read(Path.join(root, "mix.lock")) do
        {:ok, text} -> text
        {:error, _} -> ""
      end

    env = [System.version(), System.otp_release() | Enum.map(@judging, &(Config.env(&1) || ""))]

    parts =
      ["lock", lock, "settings", settings(root), "code"] ++ code(root, tree) ++ ["env" | env]

    :crypto.hash(:sha256, Enum.intersperse(parts, <<0>>)) |> Base.encode16(case: :lower)
  end

  defp settings(root) do
    text =
      try do
        root
        |> Config.read()
        |> inspect(
          limit: :infinity,
          printable_limit: :infinity,
          custom_options: [sort_maps: true]
        )
      rescue
        error -> Exception.message(error)
      end

    String.replace(text, Path.expand(root), "<root>")
  end

  defp code(root, tree) do
    if in_tree?(root, tree, Path.join(@own, "lib/gatehouse/verdicts.ex")) do
      []
    else
      _ = Application.load(:gatehouse)
      modules = Enum.sort(Application.spec(:gatehouse, :modules) || [])
      codes = StepKey.codes(modules)
      Enum.map(modules, &inspect(codes[&1]))
    end
  end

  defp in_tree?(_root, nil, _path), do: false

  defp in_tree?(root, tree, path) do
    case Path.relative_to(path, Path.expand(root)) do
      "/" <> _ ->
        false

      relative ->
        match?(
          {_, 0},
          System.cmd("git", ["cat-file", "-e", "#{tree}:#{relative}"],
            cd: root,
            stderr_to_stdout: true
          )
        )
    end
  end

  @doc "A verdict as lines: the gate, the status and each failed step with its first finding."
  @spec describe(verdict()) :: String.t()
  def describe(verdict) do
    head = "#{verdict["gate"]}: #{verdict["status"]} on tree #{verdict["tree"]}"

    Enum.map_join([head | Enum.map(verdict["failed"] || [], &failed_line/1)], "\n", & &1)
  end

  defp failed_line(%{"step" => step, "finding" => finding}), do: "  #{step}: #{finding}"
end
