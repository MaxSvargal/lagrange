defmodule Lagrange.Loop.WasteSessionTest do
  # protects: coding-loop/FR-1667 a transcript is reduced to counts and command
  # classes: rounds, peak context, weighted tokens, rounds before the first edit,
  # tool calls and output bytes by class, polls of the session's own files and
  # repeated reads; no prompt, command line or output text is kept.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Waste.Session

  @secret "hunter2-secret-token"

  defp call(n, tools, usage \\ %{}) do
    uses =
      for {{name, input}, i} <- Enum.with_index(tools) do
        %{"type" => "tool_use", "id" => "t#{n}-#{i}", "name" => name, "input" => input}
      end

    %{
      "type" => "assistant",
      "sessionId" => "sess-1",
      "gitBranch" => "loop/make-it-so/1.1",
      "timestamp" => "2026-11-28T10:0#{n}:00Z",
      "message" => %{
        "id" => "m#{n}",
        "usage" =>
          Map.merge(
            %{
              "input_tokens" => 10,
              "cache_creation_input_tokens" => 0,
              "cache_read_input_tokens" => 1000 * n,
              "output_tokens" => 100
            },
            usage
          ),
        "content" => uses
      }
    }
  end

  defp result(n, i, text) do
    %{
      "type" => "user",
      "message" => %{
        "content" => [
          %{"type" => "tool_result", "tool_use_id" => "t#{n}-#{i}", "content" => text}
        ]
      }
    }
  end

  defp bash(command), do: {"Bash", %{"command" => command}}

  defp transcript do
    [
      %{"type" => "user", "message" => %{"content" => "prompt with #{@secret}"}},
      call(1, [bash("cd /w && nice -n 19 mix format lib/a.ex > /tmp/fmt.out 2>&1")]),
      result(1, 0, String.duplicate("x", 500)),
      call(2, [bash("cat /tmp/fmt.out"), {"Read", %{"file_path" => "/w/tasks.md"}}]),
      result(2, 0, String.duplicate("y", 300)),
      result(2, 1, [%{"type" => "text", "text" => String.duplicate("z", 40)}]),
      call(3, [{"Read", %{"file_path" => "/w/tasks.md"}}, bash("sleep 5; echo #{@secret}")]),
      result(3, 0, "t"),
      result(3, 1, "w"),
      call(4, [{"Edit", %{"file_path" => "/w/a.ex"}}, bash("git -C /w status --short")]),
      result(4, 1, "M a.ex"),
      call(5, [
        bash("MIX_ENV=test timeout 60 mix test test/a_test.exs"),
        bash("tail -n 3 /tmp/fmt.out")
      ]),
      result(5, 0, "ok"),
      result(5, 1, "3 lines")
    ]
  end

  @tag scenario: "coding-loop/FR-1667/S1"
  test "the figures of a transcript" do
    row = Session.figures(transcript())

    assert row["session"] == "sess-1"
    assert row["change"] == "make-it-so"
    assert row["rounds"] == 5
    assert row["peak"] == 10 + 5000
    assert row["before_first_edit"] == 3
    assert row["tool_calls"] == 9
    assert row["polls"] == 2
    assert row["repeated_reads"] == 1
    assert row["top_read"] == %{"file" => "tasks.md", "reads" => 2}
    assert row["output_bytes"] == 500 + 300 + 40 + 1 + 1 + 6 + 2 + 7
    assert row["started_at"] == "2026-11-28T10:01:00Z"
    assert row["ended_at"] == "2026-11-28T10:05:00Z"
    assert row["weighted"] > 0

    assert row["classes"]["mix format"] == %{"calls" => 1, "bytes" => 500}
    assert row["classes"]["cat"] == %{"calls" => 1, "bytes" => 300}
    assert row["classes"]["Read"] == %{"calls" => 2, "bytes" => 41}
    assert row["classes"]["wait-loop"]["calls"] == 1
    assert row["classes"]["git status"] == %{"calls" => 1, "bytes" => 6}
    assert row["classes"]["mix test"]["calls"] == 1
    assert row["classes"]["tail"]["calls"] == 1
  end

  @tag scenario: "coding-loop/FR-1667/S1"
  test "a message streamed in two lines is one round, and a session with no call has none" do
    first = call(1, [bash("ls")])
    second = put_in(first, ["message", "content"], [])

    assert Session.figures([first, second, result(1, 0, "a")])["rounds"] == 1

    assert Session.figures([%{"type" => "user", "message" => %{"content" => "hi"}}])["rounds"] ==
             0
  end

  @tag scenario: "coding-loop/FR-1667/S2"
  test "no prompt, command text or output reaches the figures" do
    json = transcript() |> Session.figures() |> JSON.encode!()

    refute json =~ @secret
    refute json =~ "hunter2"
    refute json =~ "/tmp/fmt.out"
    refute json =~ "prompt with"
    refute json =~ "xxxx"
  end

  @tag scenario: "coding-loop/FR-1667/S2"
  test "a command that is not a plain word is class other" do
    assert Session.class("Bash", %{"command" => "$(curl evil)"}) == "other"
    assert Session.class("Bash", %{"command" => "./run --fast"}) == "run"
    assert Session.class("Bash", %{"command" => "   "}) == "other"
    assert Session.class("Bash", %{"command" => "cd /x && git -C /y log -3"}) == "git log"
    assert Session.class("Bash", %{"command" => "env A=1 nice -n 5 mix format"}) == "mix format"
    assert Session.class("Grep", %{"pattern" => @secret}) == "Grep"
  end
end
