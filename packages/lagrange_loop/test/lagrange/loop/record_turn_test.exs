defmodule Lagrange.Loop.RecordTurnTest do
  # protects: one command turns an agent CLI transcript into a replay fixture
  # that holds usage, tool names and the note only, refuses one that would
  # carry a credential, and replays to the transcript's peak.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Stand.ReplayCli

  @note %{"done" => "wrote lib/a.ex", "fragile" => "nothing", "next" => "the next task"}

  defp assistant(id, usage, content),
    do: %{
      "type" => "assistant",
      "sessionId" => "s-1",
      "cwd" => System.user_home!(),
      "message" => %{"id" => id, "usage" => usage, "content" => content}
    }

  defp usage(input, creation, read, output),
    do: %{
      "input_tokens" => input,
      "cache_creation_input_tokens" => creation,
      "cache_read_input_tokens" => read,
      "output_tokens" => output
    }

  defp transcript(note) do
    home = System.user_home!()

    [
      %{"type" => "user", "sessionId" => "s-1", "message" => %{"content" => "THE PROMPT"}},
      assistant("m1", usage(2, 15_000, 10_000, 3), [%{"type" => "thinking", "thinking" => ""}]),
      assistant("m1", usage(2, 15_000, 10_000, 250), [
        %{
          "type" => "tool_use",
          "id" => "u1",
          "name" => "Bash",
          "input" => %{"command" => "ls #{home}/secret-dir"}
        }
      ]),
      %{
        "type" => "user",
        "sessionId" => "s-1",
        "message" => %{
          "content" => [
            %{
              "type" => "tool_result",
              "tool_use_id" => "u1",
              "content" => "#{home}/secret-dir/RESULT"
            }
          ]
        }
      },
      assistant("m2", usage(2, 5_000, 25_000, 7), [%{"type" => "text", "text" => "reading"}]),
      assistant("m2", usage(2, 5_000, 25_000, 200), [
        %{
          "type" => "tool_use",
          "id" => "u2",
          "name" => "Edit",
          "input" => %{"file_path" => "lib/a.ex"}
        }
      ]),
      assistant("m3", usage(2, 700, 30_000, 900), [
        %{"type" => "tool_use", "id" => "u3", "name" => "StructuredOutput", "input" => note}
      ]),
      %{"type" => "cost-state", "sessionId" => "s-1", "totalCostUSD" => 0.12345678}
    ]
  end

  defp write!(dir, lines) do
    path = Path.join(dir, "transcript.jsonl")
    File.write!(path, Enum.map_join(lines, &[JSON.encode!(&1), "\n"]))
    path
  end

  defp record!(dir, note) do
    path = write!(dir, transcript(note))
    File.cd!(dir, fn -> Mix.Tasks.Lagrange.Loop.run(["record_turn", path, "t"]) end)
    Path.join(dir, "test/fixtures/loop/turns/t.jsonl")
  end

  @tag scenario: "coding-loop/FR-245/S1"
  test "a transcript becomes a fixture with usage, tool names and the note only", %{dir: dir} do
    fixture = record!(dir, Map.put(@note, "learned", "#{System.user_home!()}/x is slow"))
    text = File.read!(fixture)
    events = text |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

    assert [
             %{
               "type" => "assistant",
               "message" => %{"id" => "m1", "usage" => u1, "content" => c1}
             },
             %{
               "type" => "assistant",
               "message" => %{"id" => "m2", "usage" => u2, "content" => c2}
             },
             %{"type" => "assistant", "message" => %{"id" => "m3", "content" => c3}},
             %{"type" => "result", "usage" => total, "structured_output" => note}
           ] = events

    assert u1 == usage(2, 15_000, 10_000, 250)
    assert u2 == usage(2, 5_000, 25_000, 200)
    assert Enum.map(c1 ++ c2 ++ c3, & &1["name"]) == ["Bash", "Edit", "StructuredOutput"]
    assert total == usage(6, 20_700, 65_000, 1350)
    assert note["learned"] == "~/x is slow"
    refute text =~ "THE PROMPT"
    refute text =~ "secret-dir"
    refute text =~ "RESULT"
    refute text =~ System.user_home!()
  end

  @tag scenario: "coding-loop/FR-245/S2"
  test "a credential-shaped string writes no fixture", %{dir: dir} do
    note = Map.put(@note, "next", "use sk-ant-" <> String.duplicate("a", 40))

    assert_raise Mix.Error, ~r/structured_output\.next/, fn -> record!(dir, note) end
    refute File.exists?(Path.join(dir, "test/fixtures/loop/turns/t.jsonl"))
  end

  @tag scenario: "coding-loop/FR-245/S3"
  test "a recorded fixture replays to the peak of the transcript", %{dir: dir} do
    fixture = record!(dir, @note)
    stream = fixture |> File.stream!() |> Enum.map(&JSON.decode!/1)
    root = repo!(Path.join(dir, "repo"), %{"c" => %{tasks: tasks(["1.1 One"])}})

    executable =
      ReplayCli.install!(Path.join(dir, "replay"), [
        %{stream: stream, write: %{"lib/a.ex" => "a"}}
      ])

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [],
        agent: Lagrange.Loop.Agent.Cli,
        agent_opts: [executable: executable]
      )

    [turn] = events(loop, "turn")
    assert turn.data["turn_peak"] == 30_702
  end
end
