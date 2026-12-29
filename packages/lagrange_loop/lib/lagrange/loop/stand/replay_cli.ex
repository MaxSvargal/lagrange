defmodule Lagrange.Loop.Stand.ReplayCli do
  @moduledoc """
  A stub agent CLI that replays recorded `stream-json` sessions through
  the real `Lagrange.Loop.Agent.Cli` (`coding-loop/FR-142`). Turn N
  copies the files recorded for it into the worktree, prints its
  recorded stream, and keeps the prompt bytes it read on stdin, so a
  test can assert what the runner sent on each host.
  """
  @moduledoc tier: :internal

  @doc """
  Installs the stub under `dir` for `turns`, each `%{stream: [event],
  write: %{path => body}}`, and returns the executable's path.
  """
  def install!(dir, turns) do
    File.mkdir_p!(dir)

    for {turn, n} <- Enum.with_index(turns, 1) do
      turn_dir = Path.join(dir, "turn-#{n}")
      File.mkdir_p!(Path.join(turn_dir, "files"))

      File.write!(
        Path.join(turn_dir, "stream.jsonl"),
        Enum.map_join(turn.stream, &[JSON.encode!(&1), "\n"])
      )

      for {path, body} <- Map.get(turn, :write, %{}) do
        file = Path.join([turn_dir, "files", path])
        File.mkdir_p!(Path.dirname(file))
        File.write!(file, body)
      end
    end

    executable = Path.join(dir, "claude")

    File.write!(executable, """
    #!/bin/sh
    replay=#{dir}
    n=$(( $(cat "$replay/count" 2>/dev/null || echo 0) + 1 ))
    echo "$n" > "$replay/count"
    cat > "$replay/prompt-$n"
    if [ ! -f "$replay/turn-$n/stream.jsonl" ]; then
      echo "no recorded turn $n" >&2
      exit 3
    fi
    cp -R "$replay/turn-$n/files/." .
    cat "$replay/turn-$n/stream.jsonl"
    """)

    File.chmod!(executable, 0o755)
    executable
  end

  @doc "The prompt bytes each replayed turn read, in turn order."
  def prompts(dir) do
    dir
    |> Path.join("prompt-*")
    |> Path.wildcard()
    |> Enum.sort_by(
      &(&1
        |> Path.basename()
        |> String.trim_leading("prompt-")
        |> String.to_integer())
    )
    |> Enum.map(&File.read!/1)
  end

  @doc "One recorded turn of session `session` whose closing note is `done`, using `tokens` of context."
  def turn(session, done, opts \\ []) do
    tokens = Keyword.get(opts, :tokens, 1000)

    %{
      write: Keyword.get(opts, :write, %{}),
      stream: [
        %{
          "type" => "assistant",
          "session_id" => session,
          "message" => %{
            "id" => "#{session}-m1",
            "usage" => %{
              "input_tokens" => tokens,
              "cache_creation_input_tokens" => 0,
              "cache_read_input_tokens" => 0,
              "output_tokens" => 10
            },
            "content" => [%{"type" => "tool_use", "id" => "t1", "name" => "Edit"}]
          }
        },
        %{
          "type" => "result",
          "session_id" => session,
          "result" => done,
          "structured_output" => %{
            "done" => done,
            "fragile" => "nothing",
            "next" => "the next task"
          },
          "total_cost_usd" => 0.01
        }
      ]
    }
  end

  @doc "One recorded reviewer turn of session `session` that reads ten files and answers `verdict` with no findings."
  def verdict(session, verdict) do
    %{
      write: %{},
      stream: [
        %{
          "type" => "assistant",
          "session_id" => session,
          "message" => %{
            "id" => "#{session}-m1",
            "usage" => %{
              "input_tokens" => 1000,
              "cache_creation_input_tokens" => 0,
              "cache_read_input_tokens" => 0,
              "output_tokens" => 10
            },
            "content" =>
              for(n <- 1..10, do: %{"type" => "tool_use", "id" => "t#{n}", "name" => "Read"})
          }
        },
        %{
          "type" => "result",
          "session_id" => session,
          "result" => verdict,
          "structured_output" => %{"verdict" => verdict, "findings" => []},
          "total_cost_usd" => 0.01
        }
      ]
    }
  end
end
