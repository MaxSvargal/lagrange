defmodule Axonn.ModelAccess.DelegatedLineFramingTest do
  @moduledoc """
  A streamed JSON line longer than 256 bytes is framed **intact**.

  ## The defect this guards against corrupts data without erroring

  `MuonTrap.Daemon` buffers port output and calls `trim_buffer/1` on the
  trailing partial line, capping it at `@max_data_to_buffer 256`
  (`daemon.ex:85, 438-439`). Nothing raises, nothing logs. The next chunk is
  appended to the truncated head, so the line that finally emerges is
  **shorter than it should be, and still looks like a well-formed line**.

  For a JSON event stream that means silently losing usage and cost fields --
  under-reporting, which `FR-021` says is uncorrectable.

  ## ⚠️ Why the fixture straddles a chunk boundary

  MEASURED (R17, muontrap 2.0.0) via `MuonTrap.Daemon.process_data/1`:

      900-byte line arriving WHOLE      -> 1 line, 900 bytes, INTACT
      900-byte line still PARTIAL       -> remainder truncated 900 -> 256
      500 + 500 bytes forming one line  -> ONE line of 756 bytes (expected 1000)

  Row 1 is the trap: a long line that happens to land in a single chunk
  survives, so a test that emits one long line and checks its length **passes
  against the broken mechanism**. Only a line split across chunks exposes it,
  which also means the defect is chunk-boundary-dependent in production --
  intermittent, and dependent on how the OS split the pipe read.

  These tests therefore assert against `process_data/1` directly, feeding the
  split explicitly, rather than hoping the OS produces the unlucky split.
  """
  use ExUnit.Case, async: true

  # Longer than @max_data_to_buffer (256) by enough that truncation is
  # unmistakable rather than an off-by-one.
  @long_payload_bytes 1_000

  describe "🔒 the truncation defect is real and measurable (R17) (model-access/FR-002/S1)" do
    @tag subject: "Axonn.ModelAccess.Cli.Events/line-split-across-two-chunks"
    test "a line split across two chunks loses bytes from its middle" do
      # ⚠️ Asserts the DEFECT in the dependency, deliberately -- this is the
      # premise the rest of the file is built on. If muontrap ever fixes it,
      # this fails and T044's whole reason for bypassing Daemon's buffering can
      # be reconsidered.
      first = String.duplicate("a", 500)
      second = String.duplicate("b", 500)

      {[], remainder} = MuonTrap.Daemon.process_data(first)

      assert byte_size(remainder) == 256,
             "muontrap no longer truncates the held remainder at 256 bytes -- re-measure " <>
               "R17; framing may no longer need to bypass Daemon's buffering"

      {[line], _rest} = MuonTrap.Daemon.process_data(remainder <> second <> "\n")

      assert byte_size(line) == 756

      refute byte_size(line) == @long_payload_bytes,
             "the split line survived intact, so the premise of T040 no longer holds"
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/long-line-lands-whole-survives"
    test "a long line that lands WHOLE survives -- why the naive test is worthless" do
      # This is the row that makes a careless test pass against broken code.
      whole = String.duplicate("c", @long_payload_bytes)
      {[line], ""} = MuonTrap.Daemon.process_data(whole <> "\n")

      assert byte_size(line) == @long_payload_bytes,
             "even a whole-arriving long line is now truncated, so the defect is broader " <>
               "than R17 records"
    end
  end

  describe "🔒 framing keeps a long JSON line intact across chunk boundaries (FR-015) (model-access/FR-002/S1)" do
    @tag subject: "Axonn.ModelAccess.Cli.Events/result-event-split-across-chunks"
    test "a result event split across chunks parses with its usage intact" do
      # The shape that matters: a `result` event is the authoritative usage
      # record, and it is far longer than 256 bytes.
      event = result_event_json()
      assert byte_size(event) > @long_payload_bytes

      # Split it at a point that guarantees the boundary falls inside the line.
      {head, tail} = String.split_at(event, 400)

      framed = frame_chunks([head, tail <> "\n"])

      assert [line] = framed

      assert byte_size(line) == byte_size(event),
             "the framed line is #{byte_size(line)} bytes but the emitted event was " <>
               "#{byte_size(event)}. Bytes were lost silently between the two"

      assert {:ok, decoded} = Jason.decode(line)

      assert decoded["usage"]["input_tokens"] == 12_345,
             "usage did not survive framing -- this is the under-reporting FR-021 " <>
               "calls uncorrectable"

      assert decoded["total_cost_usd"] == 0.4567
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/many-chunks-one-line-still"
    test "many chunks of one line still reassemble exactly" do
      event = result_event_json()

      chunks =
        event
        |> String.graphemes()
        |> Enum.chunk_every(37)
        |> Enum.map(&Enum.join/1)

      framed = frame_chunks(chunks ++ ["\n"])

      assert [line] = framed
      assert line == event, "reassembly across #{length(chunks)} chunks lost or reordered bytes"
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/multiple-events-one-chunk-split"
    test "multiple events in one chunk are split into separate lines" do
      a = result_event_json()
      b = result_event_json(9_999)

      framed = frame_chunks([a <> "\n" <> b <> "\n"])

      assert [^a, ^b] = framed
    end

    @tag subject: "Axonn.ModelAccess.Cli.Events/trailing-partial-event-emitted-until"
    test "🔒 a trailing partial event is not emitted until its newline arrives" do
      # Emitting a partial line would hand the parser a truncated JSON document,
      # which either fails to decode or -- worse -- decodes to something
      # plausible with fields missing.
      event = result_event_json()

      assert frame_chunks([String.slice(event, 0, 300)]) == [],
             "a partial event was emitted as though complete"
    end
  end

  # ── the framing under test ────────────────────────────────────────────────

  # T044 has landed, so this drives the REAL implementation
  # (`Cli.Events.split_lines/1`) rather than a local copy of it.
  #
  # ⚠️ The earlier draft of this file defined its own `split_lines/1` as a
  # stand-in, which was correct while T044 did not exist and would be a defect
  # now: a test that reimplements the thing it tests passes whatever the
  # implementation does, including nothing. The accumulation loop below stays
  # local because it is the *test's* chunk-feeding harness, not the behaviour
  # under test -- the cap-free remainder, which is the whole of the fix, lives
  # in the module.
  defp frame_chunks(chunks) do
    {lines, _remainder} =
      Enum.reduce(chunks, {[], ""}, fn chunk, {acc, buffer} ->
        {complete, rest} = Axonn.ModelAccess.Cli.Events.split_lines(buffer <> chunk)
        {acc ++ complete, rest}
      end)

    lines
  end

  defp result_event_json(input_tokens \\ 12_345) do
    Jason.encode!(%{
      "type" => "result",
      "subtype" => "success",
      "session_id" => "0199f2a1-0000-7000-8000-00000000abcd",
      "is_error" => false,
      "num_turns" => 7,
      "total_cost_usd" => 0.4567,
      "usage" => %{
        "input_tokens" => input_tokens,
        "output_tokens" => 6_789,
        "cache_creation_input_tokens" => 1_024,
        "cache_read_input_tokens" => 2_048
      },
      "modelUsage" => %{
        "claude-opus-5" => %{
          "inputTokens" => input_tokens,
          "outputTokens" => 6_789,
          "costUSD" => 0.4567
        }
      },
      "padding" => String.duplicate("p", 700)
    })
  end
end
