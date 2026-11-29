defmodule Lagrange.Loop.AskStream do
  @moduledoc """
  Asks on the host verdict stream (`coding-loop/FR-362`): a run that parks
  appends an `ask` row, and an answered or withdrawn run a `closed` row, to
  the stream `deployment/FR-359` keeps, so an ask is seen when it is raised
  and the idle alarm (`coding-loop/FR-356`) counts the asks still open. A
  rule answer (`coding-loop/FR-364`) appends its audit row here too.

  Each row is one JSON line under 4 KiB written by a single append, the
  line shape `lagrange-verdict` writes: `row` names the kind and `id` keeps
  the row single. The stream is `LAGRANGE_VERDICTS`, else the
  `:verdicts` setting of `:lagrange_loop` (`:off` writes nothing), else
  `/var/lib/lagrange/verdicts/stream.jsonl`; a stream whose directory does
  not exist is a host without one, and nothing is written. Writing never
  raises: a failed append is a line on standard error.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Spend

  @default "/var/lib/lagrange/verdicts/stream.jsonl"
  @cut 200
  @max 4096

  @doc "The stream's path, or `nil` when this host writes none."
  @spec path() :: Path.t() | nil
  def path do
    case Lagrange.Env.get("LAGRANGE_VERDICTS") ||
           Application.get_env(:lagrange_loop, :verdicts, @default) do
      :off -> nil
      "" -> nil
      path -> Path.expand(path)
    end
  end

  @doc """
  Appends the `ask` row of the parked `run`: repository, change, task, run,
  addressee, the park's `kind` (`coding-loop/FR-792`) and the ask's shape, and the
  ask's first 200 characters.
  """
  @spec asked(struct()) :: :ok
  def asked(run) do
    ask = run.ask || ""

    append(%{
      "row" => "ask",
      "id" => id("ask", run),
      "run" => run.id,
      "repo" => Path.basename(run.repo_root),
      "root" => run.repo_root,
      "change" => run.change,
      "task" => run.task,
      "addressee" => addressee(ask),
      "kind" => Map.get(run, :kind),
      "shape" => String.slice(Spend.shape(ask), 0, @cut),
      "ask" => String.slice(ask, 0, @cut),
      "at" => now()
    })
  end

  @doc "Appends the `closed` row of `run`, ended `how` (`answered` or `withdrawn`)."
  @spec closed(struct(), String.t()) :: :ok
  def closed(run, how) do
    append(%{
      "row" => "closed",
      "id" => id("closed", run),
      "run" => run.id,
      "repo" => Path.basename(run.repo_root),
      "root" => run.repo_root,
      "change" => run.change,
      "task" => run.task,
      "how" => how,
      "at" => now()
    })
  end

  @doc """
  Appends the audit row of a rule answer to `run` (`coding-loop/FR-364`),
  written instead of an ask the runner settles itself: the rule, the
  `object`'s fields (a base rule's `paths` and `merge` commit), and
  `answered_by` `rule:NAME`.
  """
  @spec rule_answered(struct(), String.t(), map()) :: :ok
  def rule_answered(run, rule, object) do
    object
    |> Map.update("paths", [], &Enum.take(&1, 40))
    |> Map.merge(%{
      "row" => "rule_answer",
      "id" => id("rule_answer", run),
      "run" => run.id,
      "repo" => Path.basename(run.repo_root),
      "root" => run.repo_root,
      "change" => run.change,
      "task" => run.task,
      "rule" => rule,
      "answered_by" => "rule:" <> rule,
      "at" => now()
    })
    |> append()
  end

  @doc """
  Appends the audit row of a decision a standing setting made for `run`
  (`coding-loop/FR-469`, `coding-loop/FR-470`): the setting, the decision
  and its object's fields, `decided_by` `standing`.
  """
  @spec standing_decided(struct(), String.t(), String.t(), map()) :: :ok
  def standing_decided(run, setting, decision, object) do
    object
    |> Map.merge(%{
      "row" => "standing_decided",
      "id" => id("standing_decided", run),
      "run" => run.id,
      "repo" => Path.basename(run.repo_root),
      "root" => run.repo_root,
      "change" => run.change,
      "task" => run.task,
      "setting" => setting,
      "decision" => decision,
      "decided_by" => "standing",
      "at" => now()
    })
    |> append()
  end

  @doc """
  The asks of `path` still open, oldest first: each `ask` row with no
  later `closed` row of its run. What the idle alarm counts.
  """
  @spec open(Path.t() | nil) :: [map()]
  def open(path \\ path()) do
    rows =
      case path && File.read(path) do
        {:ok, body} -> body |> String.split("\n", trim: true) |> Enum.flat_map(&decode/1)
        _ -> []
      end

    rows
    |> Enum.uniq_by(& &1["id"])
    |> Enum.reduce(%{}, fn
      %{"row" => "ask", "run" => run} = row, open -> Map.put(open, run, row)
      %{"row" => "closed", "run" => run}, open -> Map.delete(open, run)
      _row, open -> open
    end)
    |> Map.values()
    |> Enum.sort_by(& &1["at"])
  end

  @doc "Who an ask waits on: a person for a filed change request, else the orchestrator."
  @spec addressee(String.t() | nil) :: String.t()
  def addressee(ask) do
    if is_binary(ask) and String.starts_with?(ask, "change request filed:"),
      do: "person",
      else: "orchestrator"
  end

  defp decode(line) do
    case JSON.decode(line) do
      {:ok, %{} = row} -> [row]
      _ -> []
    end
  end

  defp id(kind, run), do: "#{kind}:#{run.id}:#{System.os_time(:microsecond)}"

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  defp append(row) do
    with path when is_binary(path) <- path(),
         true <- File.dir?(Path.dirname(path)) do
      line = JSON.encode!(row)

      if byte_size(line) < @max do
        # One write to a file opened for append, so two writers never interleave.
        case File.write(path, line <> "\n", [:append]) do
          :ok -> :ok
          {:error, reason} -> warn("could not append to #{path}: #{inspect(reason)}")
        end
      else
        warn("a #{row["row"]} row of #{byte_size(line)} bytes is over 4 KiB")
      end
    else
      _ -> :ok
    end
  end

  defp warn(text) do
    IO.puts(:stderr, "loop: verdict stream: #{text}")
    :ok
  end
end
