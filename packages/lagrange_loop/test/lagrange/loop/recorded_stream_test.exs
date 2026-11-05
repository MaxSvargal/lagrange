defmodule Lagrange.Loop.RecordedStreamTest do
  # protects: the session's peak and the stable-point channel rest on what
  # the real agent CLI's recorded streams show, not on assumptions about it.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Prompt

  @streams Path.expand("../../fixtures/loop/streams", __DIR__)
  @marker "LOOP-MARKER-7Q"

  defp recorded(name) do
    @streams
    |> Path.join("#{name}.jsonl")
    |> File.stream!()
    |> Enum.map(&JSON.decode!/1)
  end

  defp contexts(stream) do
    for %{"type" => "assistant", "message" => %{"id" => id, "usage" => u}} <- stream,
        uniq: true,
        do:
          {id,
           u["input_tokens"] + u["cache_creation_input_tokens"] + u["cache_read_input_tokens"]}
  end

  defp model_text(stream) do
    for %{"type" => "assistant", "message" => %{"content" => content}} <- stream,
        %{"type" => "text", "text" => text} <- content,
        into: "",
        do: text
  end

  defp channel(output) do
    case JSON.decode!(output) do
      %{"decision" => "block", "reason" => reason} when is_binary(reason) ->
        "block_reason"

      %{"hookSpecificOutput" => %{"additionalContext" => text}} when is_binary(text) ->
        "additional_context"
    end
  end

  @tag scenario: "coding-loop/FR-052/S4"
  test "a recorded session's peak is its largest call, not the result's sum", %{dir: dir} do
    stream = recorded("usage_peak")
    contexts = stream |> contexts() |> Enum.map(&elem(&1, 1))
    %{"usage" => u} = Enum.find(stream, &(&1["type"] == "result"))
    total = u["input_tokens"] + u["cache_creation_input_tokens"] + u["cache_read_input_tokens"]
    assert length(contexts) >= 3
    assert Enum.max(contexts) < total

    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, replay: stream}])

    [turn] = events(loop, "turn")
    assert turn.data["turn_peak"] == Enum.max(contexts)
    assert hd(events(loop, "closed")).data["peak"] == Enum.max(contexts)
  end

  @tag scenario: "coding-loop/FR-053/S7"
  test "the stable-point message goes through a channel the recordings show reaching the model" do
    version = @streams |> Path.join("cli-version.txt") |> File.read!() |> String.trim()
    [cli] = Regex.run(~r/^\d+\.\d+\.\d+/, version)

    streams = Map.new(~w(additional_context block_reason), &{&1, recorded("channel_" <> &1)})

    for {_name, stream} <- streams,
        do: assert(Enum.find(stream, &(&1["subtype"] == "init"))["claude_code_version"] == cli)

    reached = for {name, stream} <- streams, model_text(stream) =~ @marker, do: name

    assert reached != [],
           "neither channel reached the model on #{version}: the soft limit falls back to the hard stop"

    expected = if "additional_context" in reached, do: "additional_context", else: "block_reason"
    assert channel(Prompt.soft_output()) == expected
  end
end
