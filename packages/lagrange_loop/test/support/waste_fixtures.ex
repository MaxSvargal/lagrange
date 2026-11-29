defmodule Lagrange.Loop.WasteFixtures do
  @moduledoc """
  Transcripts and `waste` events for the waste tests (`coding-loop/FR-1667`):
  a session of N rounds written where an account's home keeps it, and an event
  row dated at will.
  """

  alias Lagrange.Loop.Repo
  alias Lagrange.Loop.Store.Event

  @doc """
  Writes `DIR/ACCOUNT/.claude/projects/PROJECT/SESSION.jsonl` of `rounds` model
  calls, each a `Bash` of `command` whose output holds `bytes` bytes; the file's
  mtime is `at` (a `DateTime`, now when nil). Returns the path.
  """
  def transcript!(dir, account, session, rounds, opts \\ []) do
    command = Keyword.get(opts, :command, "cat notes.txt")
    bytes = Keyword.get(opts, :bytes, 10)
    branch = Keyword.get(opts, :branch, "loop/some-change/1.1")
    path = Path.join([dir, account, ".claude", "projects", "-p", session <> ".jsonl"])
    File.mkdir_p!(Path.dirname(path))

    lines =
      for n <- 1..rounds//1,
          line <- [call(session, branch, n, command), result(session, n, bytes)] do
        JSON.encode!(line)
      end

    File.write!(path, Enum.join(lines, "\n") <> "\n")

    if at = opts[:at],
      do: File.touch!(path, DateTime.to_unix(at))

    path
  end

  defp call(session, branch, n, command) do
    %{
      "type" => "assistant",
      "sessionId" => session,
      "gitBranch" => branch,
      "timestamp" =>
        "2026-11-28T10:00:#{String.pad_leading(Integer.to_string(rem(n, 60)), 2, "0")}Z",
      "message" => %{
        "id" => "#{session}-m#{n}",
        "usage" => %{
          "input_tokens" => 10,
          "cache_creation_input_tokens" => 0,
          "cache_read_input_tokens" => 100 * n,
          "output_tokens" => 10
        },
        "content" => [
          %{
            "type" => "tool_use",
            "id" => "#{session}-t#{n}",
            "name" => "Bash",
            "input" => %{"command" => command}
          }
        ]
      }
    }
  end

  defp result(session, n, bytes) do
    %{
      "type" => "user",
      "message" => %{
        "content" => [
          %{
            "type" => "tool_result",
            "tool_use_id" => "#{session}-t#{n}",
            "content" => String.duplicate("x", bytes)
          }
        ]
      }
    }
  end

  @doc """
  Records a `waste` event of `root` for a session, dated `at`: `fields` are
  merged over a quiet row (10 rounds, peak 1000, no polls, class `cat` of 10 bytes).
  """
  def row!(root, session, at, fields \\ %{}) do
    data =
      Map.merge(
        %{
          "session" => session,
          "rounds" => 10,
          "peak" => 1000,
          "weighted" => 5000,
          "before_first_edit" => 2,
          "polls" => 0,
          "repeated_reads" => 0,
          "classes" => %{"cat" => %{"calls" => 1, "bytes" => 10}},
          "ended_at" => DateTime.to_iso8601(at)
        },
        fields
      )

    {change, data} = Map.pop(data, "change", "some-change")
    {task, data} = Map.pop(data, "task", "1.1")

    event =
      Ash.create!(
        Event,
        %{repo_root: Path.basename(root), change: change, task: task, kind: "waste", data: data},
        action: :record
      )

    Repo.query!("update events set inserted_at = $1 where seq = $2", [at, event.seq])
    event
  end
end
