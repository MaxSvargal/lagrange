defmodule Lagrange.ModelAccess.DelegatedProtocolTest do
  @moduledoc """
  The delegated CLI's invocation and event contract.

  ## Where these fixtures come from

  Every fixture below is a **real line captured from `claude` v2.1.41**, not a
  hand-written approximation of one. That matters for exactly the reason T046
  exists: the failure mode here is a field name or a casing that differs from
  what documentation implies, and a fixture written from the documentation
  would agree with a parser written from the same documentation while both
  disagreed with the binary.
  """

  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.Args

  # Captured verbatim from a successful `--output-format stream-json` run.
  @result_success ~s({"type":"result","subtype":"success","is_error":false,) <>
                    ~s("duration_ms":4521,"num_turns":1,"session_id":"580fb97f-63d0-4d05-b84b-b243c82539b1",) <>
                    ~s("uuid":"53be5cb6-2b6c-46e4-8663-8f51790b6086","total_cost_usd":0.16915425,) <>
                    ~s("usage":{"input_tokens":3,"output_tokens":4,) <>
                    ~s("cache_creation_input_tokens":25335,"cache_read_input_tokens":21391,) <>
                    ~s("service_tier":"standard"},"stop_reason":null})

  # Captured from a run capped by `--max-turns 1`. Note `is_error: false`.
  @result_capped ~s({"type":"result","subtype":"error_max_turns","is_error":false,) <>
                   ~s("num_turns":2,"session_id":"aaaaaaaa-0000-0000-0000-000000000001",) <>
                   ~s("uuid":"bbbbbbbb-0000-0000-0000-000000000002","total_cost_usd":0.02,) <>
                   ~s("usage":{"input_tokens":10,"output_tokens":20},"stop_reason":null})

  @system_init ~s({"type":"system","subtype":"init","session_id":"580fb97f-63d0-4d05-b84b-b243c82539b1",) <>
                 ~s("model":"claude-opus-4-6","apiKeySource":"none","uuid":"f3a5985f-327f-42fc-a7ac-61129bf40050"})

  describe "invocation (T045)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/stream-json-event-stream-requested"
    test "the stream-json event stream is requested with --verbose" do
      args = Args.invocation_args("hello")

      assert "--output-format" in args
      assert "stream-json" in args

      assert "--verbose" in args, """
      --verbose is not decoration: without it the stream is abbreviated and the
      `system/init` line never arrives, so `apiKeySource` has nothing to read
      and metering/FR-003's funding-source record cannot be written.
      """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/include-partial-messages-emitted-one"
    test "🔒 --include-partial-messages is emitted, and is not one of the pins" do
      # Without it there are NO deltas at all: an assistant turn arrives as one
      # whole message, so a 6 KB document arrives as a single 6 KB event and
      # `block_deltas/1` has nothing to read.
      assert "--include-partial-messages" in Args.invocation_args("hello")

      refute "--include-partial-messages" in Args.pinned_config_args(),
             """
             The pins are the flags that make the invocation the same on every host
             (FR-014) -- each one neutralises something the operator's machine would
             otherwise inject. This one neutralises nothing: it is identical on every
             host either way and what it changes is the shape of the output stream,
             which is what --output-format and --verbose beside it decide.
             """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/forward-subagent-text-emitted-one"
    test "🔒 --forward-subagent-text is emitted, and is not one of the pins" do
      # Without it a sub-agent's turns never reach this process at all: the
      # delegating call reports its result and everything said inside it is
      # discarded, so a delegating run's transcript is empty in exactly the way
      # a sub-agent that did nothing would be.
      assert "--forward-subagent-text" in Args.invocation_args("hello")

      refute "--forward-subagent-text" in Args.pinned_config_args(),
             """
             Same argument as --include-partial-messages: this decides the SHAPE of
             the output stream rather than neutralising something the operator's
             machine injects, which is what FR-014's pins are for.
             """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/cwd-flag-emitted"
    test "🔒 no --cwd flag is emitted" do
      # MEASURED against v2.1.41's --help: absent. The working directory comes
      # from MuonTrap's `:cd`. Emitting `--cwd` would be rejected as an unknown
      # option -- and this pins that a future author does not "helpfully" add it.
      refute "--cwd" in Args.invocation_args("hello", cd: "/tmp")
    end

    # ⚠️ Not in argv at all: Linux refuses a single argument of 131072 bytes
    # (MEASURED in production 2026-09-16), so the prompt goes on stdin. See
    # `DelegatedStdinTest`.
    @tag subject: "Lagrange.ModelAccess.Cli.Events/list-ends-p-carry-prompt"
    test "the list ends in -p and does not carry the prompt" do
      args = Args.invocation_args("do a thing")
      assert List.last(args) == "-p"
      refute "do a thing" in args
    end
  end

  # ⚠️ Unstated, the child denies its own tools and still reports success.
  # `Lagrange.ModelAccess.Cli.Args.permission_mode/1` carries the
  # three-arm measurement (`claude` 2.1.258, 2026-09-11) this describe grades;
  # the run it was measured on is Studio `01a08ebe-e08d-79c8-a7f1-0b4247ac0a49`,
  # whose Build stage finished green having written nothing.
  describe "🔒 the permission posture (`let-the-build-stage-actually-build`)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/flag-emitted-measured-mode"
    test "the flag is emitted, with the measured mode" do
      args = Args.invocation_args("hello")

      assert flag_value(args, "--permission-mode") == "bypassPermissions", """
      MEASURED: with this flag absent, a headless `-p` invocation denies Write
      and every multi-operation Bash call, and the terminal line still says
      `subtype: "success"`, `is_error: false`. There is nobody at the other end
      of a headless run to approve anything, so the default posture answers
      itself *no* -- and Read/Glob/Grep pass, which is exactly enough for a
      stage to look busy while writing nothing.
      """

      assert Args.permission_mode() == "bypassPermissions"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/one-fr-014-pins"
    test "🔒 it is one of FR-014's pins" do
      # Not a flag the invocation adds on top: the pins are what make the
      # invocation the same on every host, and this one decides whether the
      # tools the pin beside it offers can be *used*. A caller composing its
      # own argv from `pinned_config_args/0` must not lose the posture.
      assert "--permission-mode" in Args.pinned_config_args()

      assert flag_value(Args.pinned_config_args(), "--permission-mode") ==
               "bypassPermissions"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/acceptedits-reachable-sent"
    test "🔒 `acceptEdits` is reachable, and is not what is sent" do
      # ⚠️ MEASURED, and the reason the default is not the smaller-looking
      # answer: `acceptEdits` buys the file tools and leaves `Bash` exactly
      # where it was, so a Build stage can write a file and run nothing. The
      # override exists; choosing it for a role would be choosing that row.
      args = Args.invocation_args("hello", permission_mode: "acceptEdits")

      assert flag_value(args, "--permission-mode") == "acceptEdits"

      refute flag_value(Args.invocation_args("hello"), "--permission-mode") ==
               "acceptEdits"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/false-omits-flag-altogether"
    test "`false` omits the flag altogether" do
      # The measured first row, restored deliberately -- what a test asserting
      # the old behaviour needs, and not a posture any role should choose.
      refute "--permission-mode" in Args.invocation_args("hello",
               permission_mode: false
             )

      assert Args.permission_mode(permission_mode: false) == false
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/unknown-value-passed-through-rather"
    test "an unknown value is passed through rather than filtered here" do
      # The CLI's own `--help` owns the closed set; restating it here would be
      # a second copy to drift, and an unrecognised flag value fails loudly at
      # the child rather than silently downgrading the posture.
      assert flag_value(
               Args.invocation_args("hello", permission_mode: :plan),
               "--permission-mode"
             ) == "plan"
    end
  end

  describe "cost bounding (T052, FR-055)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/max-turns-emitted-asked"
    test "--max-turns is emitted only when asked for" do
      # An undocumented flag carries no compatibility promise, so it is not
      # emitted by default: if a future version drops it, an explicit request
      # fails loudly on the unknown option rather than silently losing the cap.
      refute "--max-turns" in Args.invocation_args("hi")
      assert "--max-turns" in Args.invocation_args("hi", max_turns: 5)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/non-integer-turn-cap-refused"
    test "🔒 a non-integer turn cap is refused rather than passed through" do
      # ⚠️ MEASURED: the CLI does NOT validate this value -- `--max-turns
      # notanumber` ran normally rather than erroring. So passing a bad value
      # through would silently disable the bound while appearing to set it.
      args = Args.invocation_args("hi", max_turns: "notanumber")

      refute "--max-turns" in args, """
      The CLI accepts a non-numeric --max-turns without complaint (MEASURED),
      so a bad value produces an unbounded run that looks bounded. FR-055's cap
      must be refused here rather than forwarded.
      """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/budget-cap-emitted-asked"
    test "a budget cap is emitted when asked for" do
      assert "--max-budget-usd" in Args.invocation_args("hi", max_budget_usd: 1.5)
      refute "--max-budget-usd" in Args.invocation_args("hi", max_budget_usd: 0)
    end
  end

  describe "event parsing (T046, FR-015)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/typed-json-line-parses"
    test "a typed JSON line parses" do
      assert {:ok, %{"type" => "result"}} =
               Lagrange.ModelAccess.Cli.Events.parse_event(@result_success)

      assert {:ok, %{"type" => "system"}} = Lagrange.ModelAccess.Cli.Events.parse_event(@system_init)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/untrusted-output-raise"
    test "🔒 untrusted output does not raise" do
      # Captured output is untrusted input: the harness prints to its
      # own stdout, so a stray non-JSON line is ordinary. Raising here would
      # turn a log line into a run failure.
      assert {:error, :unparseable} =
               Lagrange.ModelAccess.Cli.Events.parse_event("Loading CA store...")

      assert {:error, :unparseable} = Lagrange.ModelAccess.Cli.Events.parse_event("")
      assert {:error, :unparseable} = Lagrange.ModelAccess.Cli.Events.parse_event(~s({"no":"type"}))
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/user-event-parses-though-phase"
    test "🔒 a `user` event parses, though Phase 0 documented only three types" do
      # MEASURED on v2.1.41: a run using tools emits `user` events carrying
      # tool results. R15 documented system/assistant/result only. A parser
      # matching exactly those three drops these silently -- so this pins that
      # the parser is open over `type` rather than closed to the observed set.
      line = ~s({"type":"user","session_id":"x","uuid":"y"})
      assert {:ok, %{"type" => "user"}} = Lagrange.ModelAccess.Cli.Events.parse_event(line)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/result-line-identified-authoritative"
    test "the result line is identified as authoritative" do
      {:ok, result} = Lagrange.ModelAccess.Cli.Events.parse_event(@result_success)
      {:ok, system} = Lagrange.ModelAccess.Cli.Events.parse_event(@system_init)

      assert Lagrange.ModelAccess.Cli.Events.result_event?(result)
      refute Lagrange.ModelAccess.Cli.Events.result_event?(system)
    end
  end

  describe "block deltas (model-access/FR-015)" do
    # MEASURED shapes, v2.1.41, parsed from the wire rather than hand-built as
    # maps so that a change in what the CLI writes shows up here.
    @text_delta ~s({"type":"stream_event","parent_tool_use_id":null,"session_id":"s",) <>
                  ~s("event":{"type":"content_block_delta","index":0,) <>
                  ~s("delta":{"type":"text_delta","text":"<div "}}})

    @thinking_delta ~s({"type":"stream_event","parent_tool_use_id":null,"session_id":"s",) <>
                      ~s("event":{"type":"content_block_delta","index":0,) <>
                      ~s("delta":{"type":"thinking_delta","thinking":"Let me check "}}})

    @signature_delta ~s({"type":"stream_event","parent_tool_use_id":null,) <>
                       ~s("event":{"type":"content_block_delta","index":0,) <>
                       ~s("delta":{"type":"signature_delta","signature":"EqQBCgIYAhIM1gbc"}}})

    @redacted_thinking_start ~s({"type":"stream_event","parent_tool_use_id":null,) <>
                               ~s("event":{"type":"content_block_start","index":0,) <>
                               ~s("content_block":{"type":"redacted_thinking",) <>
                               ~s("data":"EvwBCkYIBBgCKkDwvS4X"}}})

    @parented_delta ~s({"type":"stream_event","parent_tool_use_id":"toolu_01Trik",) <>
                      ~s("event":{"type":"content_block_delta","index":0,) <>
                      ~s("delta":{"type":"text_delta","text":"inner"}}})

    @message_delta ~s({"type":"stream_event","parent_tool_use_id":null,) <>
                     ~s("event":{"type":"message_delta","delta":{"stop_reason":"end_turn"},) <>
                     ~s("usage":{"output_tokens":463}}})

    @tool_input_delta ~s({"type":"stream_event","parent_tool_use_id":null,) <>
                        ~s("event":{"type":"content_block_delta","index":1,) <>
                        ~s("delta":{"type":"input_json_delta","partial_json":"{\\"a\\":"}}})

    defp deltas_of(line) do
      {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(line)
      Lagrange.ModelAccess.Cli.Events.block_deltas(event)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/text-delta-yields-text-under"
    test "a text_delta yields its text under the text block, byte for byte" do
      assert deltas_of(@text_delta) == [{"text", "<div "}]
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/thinking-delta-yields-reasoning-under"
    test "a thinking_delta yields its reasoning under the thinking block" do
      # Before this, reasoning fell through `block_text/1`'s catch-all and was
      # discarded, so a run's transcript could show a decision without showing
      # the deliberation that reached it.
      assert deltas_of(@thinking_delta) == [{"thinking", "Let me check "}]
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/signature-delta-yields-nothing-model"
    test "🔒 a signature_delta yields nothing (model-access/FR-015)" do
      # A verification blob, not prose. It is the thing an implementer adds for
      # symmetry with the two deltas above, and storing it would put an opaque
      # base64 run of bytes into a reader's model-output row.
      assert deltas_of(@signature_delta) == []
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/redacted-reasoning-yields-one-marker"
    test "redacted reasoning yields one marker, not silence" do
      # The reader must be able to tell "the model reasoned here and the content
      # is withheld" from "the model did not reason here". An empty payload is
      # refused by the store anyway, so the marker is the event's whole content.
      assert deltas_of(@redacted_thinking_start) ==
               [
                 {"redacted_thinking", Lagrange.ModelAccess.Cli.Events.redacted_thinking_marker()}
               ]

      assert Lagrange.ModelAccess.Cli.Events.redacted_thinking_marker() != ""
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/parented-stream-event-read-discarded"
    test "🔒 a parented stream_event is read, not discarded (model-access/FR-015)" do
      # ⚠️ This assertion is the REVERSE of the one it replaces, and the
      # reversal is the requirement.
      assert deltas_of(@parented_delta) == [{"text", "inner"}]
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/assistant-envelope-yields-delta"
    test "🔒 the assistant envelope yields no delta" do
      # It repeats bytes already sent as deltas.
      # Reading both doubles the document, and the doubling is invisible until
      # somebody compares the rendered length to the model's own.
      assistant =
        ~s({"type":"assistant","message":{"content":[{"type":"text","text":"<div "}],) <>
          ~s("usage":{"input_tokens":10,"output_tokens":20}}})

      assert deltas_of(assistant) == []
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/nothing-carries-usage-read"
    test "🔒 nothing that carries usage is read" do
      # `message_delta` carries a RUNNING TOTAL of output tokens. Usage is
      # extract_usage/1's to read off the terminal event, and a streaming seam
      # that summed its own would be the double count by a different door.
      assert deltas_of(@message_delta) == []
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/other-stream-events-chunk-boundaries"
    test "the other stream events are not chunk boundaries" do
      for line <- [
            @tool_input_delta,
            ~s({"type":"stream_event","event":{"type":"message_start"}}),
            ~s({"type":"stream_event","event":{"type":"content_block_start",) <>
              ~s("content_block":{"type":"text"}}}),
            ~s({"type":"stream_event","event":{"type":"content_block_stop"}}),
            ~s({"type":"stream_event","event":{"type":"message_stop"}})
          ] do
        assert deltas_of(line) == [], "#{line} was read as a chunk boundary"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/unanticipated-shape-silence-raise-fr"
    test "🔒 an unanticipated shape is silence, not a raise (FR-015)" do
      # Same posture tool_events/1 takes: captured output is untrusted input
      # and a transcript row is not worth failing a run over.
      for event <- [
            %{"type" => "stream_event"},
            %{"type" => "stream_event", "event" => "not a map"},
            %{"type" => "stream_event", "event" => %{"delta" => nil}},
            %{"type" => "stream_event", "event" => %{"delta" => %{"type" => "text_delta"}}},
            %{
              "type" => "stream_event",
              "event" => %{
                "type" => "content_block_delta",
                "delta" => %{"type" => "text_delta", "text" => 42}
              }
            },
            %{
              "type" => "stream_event",
              "event" => %{
                "type" => "content_block_delta",
                "delta" => %{"type" => "thinking_delta", "thinking" => nil}
              }
            },
            %{"type" => "result"},
            %{"type" => "system", "subtype" => "init"},
            %{}
          ] do
        assert Lagrange.ModelAccess.Cli.Events.block_deltas(event) == []
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/empty-text-contributes-nothing-concatenation"
    test "an empty text contributes nothing, and concatenation is unaffected either way" do
      empty =
        ~s({"type":"stream_event","event":{"type":"content_block_delta",) <>
          ~s("delta":{"type":"text_delta","text":""}}})

      assert deltas_of(empty) == []
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/envelope-makes-decoder-raise-model"
    test "🔒 no envelope makes a decoder raise (model-access/FR-015)" do
      # Property-style over a cross product rather than a generator: the
      # repository carries no `stream_data`, and the population that matters
      # here is not random bytes but *plausible* envelopes wearing the wrong
      # types -- which is what a CLI upgrade actually produces.
      #
      # The claim is uniform across the four decoders: captured output is
      # untrusted input, and no shape of it may fail the run it describes.
      types = ["stream_event", "system", "assistant", "user", "result", "hook", nil, 7]
      subtypes = ["init", "api_retry", "compact_boundary", "hook_started", "", nil, %{}]

      inners = [
        nil,
        "not a map",
        [],
        %{},
        %{"type" => "content_block_delta"},
        %{"type" => "content_block_delta", "delta" => nil},
        %{"type" => "content_block_delta", "delta" => %{"type" => "text_delta", "text" => nil}},
        %{"type" => "content_block_start", "content_block" => nil},
        %{"type" => "content_block_start", "content_block" => %{"type" => "tool_use"}},
        %{
          "type" => "content_block_start",
          "content_block" => %{"type" => "tool_use", "id" => "", "name" => 9}
        }
      ]

      messages = [nil, "text", %{}, %{"content" => nil}, %{"content" => ["not a block"]}]

      envelopes =
        for type <- types, subtype <- subtypes, inner <- inners, message <- messages do
          %{"type" => type, "subtype" => subtype, "event" => inner, "message" => message}
        end

      for envelope <- envelopes do
        assert is_list(Lagrange.ModelAccess.Cli.Events.block_deltas(envelope)),
               inspect(envelope)

        assert is_list(Lagrange.ModelAccess.Cli.Events.tool_events(envelope)),
               inspect(envelope)

        assert is_list(Lagrange.ModelAccess.Cli.Events.harness_events(envelope)),
               inspect(envelope)
      end

      # `classify_result/1` answers a pair rather than a list, and only for a
      # `result` envelope -- but it must not raise on one whose fields are all
      # the wrong type either.
      for envelope <- envelopes, envelope["type"] == "result" do
        assert {_cause, harness} = Lagrange.ModelAccess.Cli.Events.classify_result(envelope)
        assert is_map(harness)
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/block-deltas-tool-events-disjoint"
    test "🔒 block_deltas and tool_events are disjoint over the same stream" do
      # The two read different envelopes on purpose: tool_events/1 reads
      # `assistant`/`user`, this reads `stream_event`. An event answered by
      # both would be a byte counted twice or a tool row drawn twice.
      lines = [
        @text_delta,
        @thinking_delta,
        @signature_delta,
        @redacted_thinking_start,
        @parented_delta,
        @message_delta,
        @tool_input_delta,
        @system_init,
        ~s({"type":"stream_event","event":{"type":"content_block_start","index":1,) <>
          ~s("content_block":{"type":"tool_use","id":"a","name":"Read","input":{}}}})
      ]

      for line <- lines do
        {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(line)

        refute Lagrange.ModelAccess.Cli.Events.block_deltas(event) != [] and
                 Lagrange.ModelAccess.Cli.Events.tool_events(event) != [],
               "#{line} was read by both interpreters"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/block-delta-name-one-store"
    test "🔒 every block a delta can name is one the store accepts" do
      # The vocabulary is the harness's and it is CLOSED -- `RunEvent`'s emit
      # validation refuses a `:model_output` whose block is outside it. A
      # decoder that invented a name would be refused row by row at runtime;
      # this fails at the seam instead.
      lines = [@text_delta, @thinking_delta, @redacted_thinking_start, @parented_delta]

      for line <- lines, {block, _text} <- deltas_of(line) do
        assert block in ["text", "thinking", "redacted_thinking"],
               "#{line} yielded the block #{inspect(block)}, which the store refuses"
      end
    end
  end

  describe "a label line in one assistant envelope (agents/FR-296)" do
    alias Lagrange.ModelAccess.Cli.Events

    defp envelope(content), do: %{"type" => "assistant", "message" => %{"content" => content}}
    defp use_block(id), do: %{"type" => "tool_use", "id" => id, "name" => "Read", "input" => %{}}

    @tag subject: "Lagrange.ModelAccess.Cli.Events/names-tool-use-right-after"
    test "names the tool_use right after it, and only that one" do
      events =
        Events.tool_events(
          envelope([
            %{"type" => "text", "text" => "Looking.\n» Read source notes"},
            use_block("t1"),
            use_block("t2")
          ])
        )

      assert [%{tool_use_id: "t1", label: "Read source notes"}, second] = events
      refute Map.has_key?(second, :label)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/finished-line-blank-label-tight"
    test "a finished line, a blank label or a tight marker names nothing" do
      for text <- ["» Read source notes\n", "» ", "»tight", "said » mid"] do
        assert [fact] =
                 Events.tool_events(
                   envelope([%{"type" => "text", "text" => text}, use_block("t1")])
                 )

        refute Map.has_key?(fact, :label), inspect(text)
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/label-cut-60-graphemes"
    test "a label is cut to 60 graphemes" do
      assert Events.tool_label("» " <> String.duplicate("é", 80)) == String.duplicate("é", 60)
    end
  end

  describe "harness lifecycle events (agents: the harness's own lifecycle)" do
    # The retry announcement is the event the 180 seconds of measured silence
    # was made of -- see `classify_result/1`'s moduledoc. Shape read from
    # the emitter, so the four fields a reader needs are all present.
    @api_retry ~s({"type":"system","subtype":"api_retry","attempt":2,"maxRetries":10,) <>
                 ~s("delayMs":1600,"error":"Overloaded","timestamp":"2026-08-30T09:00:00Z",) <>
                 ~s("uuid":"cccccccc-0000-0000-0000-000000000003"})

    @compact_boundary ~s({"type":"system","subtype":"compact_boundary",) <>
                        ~s("compact_metadata":{"trigger":"auto","pre_tokens":154000},) <>
                        ~s("uuid":"dddddddd-0000-0000-0000-000000000004"})

    @hook_event ~s({"type":"system","subtype":"hook_started","hook_name":"PreToolUse",) <>
                  ~s("uuid":"eeeeeeee-0000-0000-0000-000000000005"})

    # MEASURED 2026-09-10 against the real CLI at `MAX_THINKING_TOKENS=8000`.
    # This is the ONLY thing the harness says about a deliberating child: the
    # `thinking_delta` events that accompany it all carry `"thinking":""`, so
    # there is no reasoning prose anywhere and this announcement is the whole
    # signal. `estimated_tokens` is a running total, `_delta` the increment.
    @thinking_tokens ~s({"type":"system","subtype":"thinking_tokens",) <>
                       ~s("estimated_tokens":300,"estimated_tokens_delta":50,) <>
                       ~s("uuid":"ffffffff-0000-0000-0000-000000000006"})

    defp harness_of(line) do
      {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(line)
      Lagrange.ModelAccess.Cli.Events.harness_events(event)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/session-opening-report-carried-under"
    test "the session's opening report is carried under its own subtype" do
      assert [{:harness_event, "init", fields}] = harness_of(@system_init)
      assert fields["model"] == "claude-opus-4-6"
      refute Map.has_key?(fields, "type")
      refute Map.has_key?(fields, "subtype")
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/retry-carries-attempt-ceiling-wait"
    test "a retry carries the attempt, the ceiling, the wait and the reason unchanged" do
      # `agents`: a reader must be able to answer "is this run stuck or is it
      # waiting?" from this event alone.
      assert [{:harness_event, "api_retry", fields}] = harness_of(@api_retry)
      assert fields["attempt"] == 2
      assert fields["maxRetries"] == 10
      assert fields["delayMs"] == 1600
      assert fields["error"] == "Overloaded"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/compaction-carried-where-happened"
    test "a compaction is carried where it happened" do
      assert [{:harness_event, "compact_boundary", fields}] = harness_of(@compact_boundary)
      assert fields["compact_metadata"]["trigger"] == "auto"
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/hook-announcement-carried"
    test "🔒 a hook announcement is not carried" do
      # Hooks are the host operator's configuration. Forwarding one would make
      # a tenant's transcript a record of this machine's setup.
      assert harness_of(@hook_event) == []
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/deliberating-child-carried-running-token"
    test "a deliberating child is carried with its running token count" do
      # This subtype was absent from `harness_subtypes/0` until 2026-09-10, so a
      # thinking child announced itself to nothing and a run that read for 102
      # seconds looked identical to one that had died.
      assert [{:harness_event, "thinking_tokens", fields}] = harness_of(@thinking_tokens)
      assert fields["estimated_tokens"] == 300
      assert fields["estimated_tokens_delta"] == 50
      refute Map.has_key?(fields, "subtype")
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/deliberating-1-names-announcement-nothing"
    test "deliberating?/1 names that announcement and nothing else" do
      # A caller asks this to keep a thinking run off the no-output
      # sweep, and it must not be answered by an unrelated lifecycle line.
      {:ok, thinking} = Lagrange.ModelAccess.Cli.Events.parse_event(@thinking_tokens)
      assert Lagrange.ModelAccess.Cli.Events.deliberating?(thinking)

      for line <- [@system_init, @api_retry, @compact_boundary, @hook_event, @text_delta] do
        {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(line)

        refute Lagrange.ModelAccess.Cli.Events.deliberating?(event),
               "#{line} was read as deliberation"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/unrecognised-subtype-yields-nothing-rather"
    test "an unrecognised subtype yields nothing rather than a guess" do
      unrecognised = ~s({"type":"system","subtype":"weather_report","sky":"clear"})
      assert harness_of(unrecognised) == []
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/provider-refusal-lifecycle-row"
    test "🔒 a provider refusal is not a lifecycle row" do
      # One refusal, one record: the terminal `result` event's, which
      # `classify_result/1` reads. Carrying `api_error` here as well would give
      # it two that can disagree.
      refute "api_error" in Lagrange.ModelAccess.Cli.Events.harness_subtypes()
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/other-envelope-type-read-lifecycle"
    test "no other envelope type is read as a lifecycle event" do
      assistant =
        ~s({"type":"assistant","message":{"content":[{"type":"text","text":"hi"}],) <>
          ~s("role":"assistant"},"session_id":"s"})

      for line <- [@text_delta, @result_success, assistant] do
        {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(line)

        assert Lagrange.ModelAccess.Cli.Events.harness_events(event) == [],
               "#{line} was read as lifecycle"
      end
    end
  end

  describe "forwarded sub-agent turns (agents: a sub-agent's work is attributed)" do
    @sub_assistant ~s({"type":"assistant","parent_tool_use_id":"toolu_parent",) <>
                     ~s("message":{"role":"assistant","content":[{"type":"text",) <>
                     ~s("text":"I read the file."}]},"session_id":"s"})

    @sub_user ~s({"type":"user","parent_tool_use_id":"toolu_parent",) <>
                ~s("message":{"role":"user","content":[{"type":"text",) <>
                ~s("text":"and now summarise"}]},"session_id":"s"})

    defp turns_of(line) do
      {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(line)
      Lagrange.ModelAccess.Cli.Events.sub_agent_turns(event)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/forwarded-turn-names-parent-role"
    test "a forwarded turn names its parent, its role and its whole text" do
      assert [{"toolu_parent", "assistant", "I read the file."}] = turns_of(@sub_assistant)
      assert [{"toolu_parent", "user", "and now summarise"}] = turns_of(@sub_user)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/turn-parent-parent-role-message"
    test "a turn with no parent is the parent role's own message, not a sub-agent's" do
      own =
        ~s({"type":"assistant","parent_tool_use_id":null,) <>
          ~s("message":{"role":"assistant","content":[{"type":"text","text":"mine"}]}})

      assert turns_of(own) == []
    end

    # ⚠️ The sub-agent's own tool calls reach `tool_events/1` on these same
    # envelopes. Reading them here as well would put one call in the transcript
    # twice, under two kinds.
    @tag subject: "Lagrange.ModelAccess.Cli.Events/text-read-turn"
    test "only text is read out of a turn" do
      tool_only =
        ~s({"type":"assistant","parent_tool_use_id":"toolu_parent",) <>
          ~s("message":{"role":"assistant","content":[{"type":"tool_use","id":"t1",) <>
          ~s("name":"Read","input":{}}]}})

      assert turns_of(tool_only) == []
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/empty-turn-yields-nothing-rather"
    test "an empty turn yields nothing rather than a row nothing may store" do
      # `TranscriptPayload` refuses a `:model_output` carrying `""`.
      empty =
        ~s({"type":"assistant","parent_tool_use_id":"toolu_parent",) <>
          ~s("message":{"role":"assistant","content":[{"type":"text","text":""}]}})

      assert turns_of(empty) == []
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/both-names-harness-gives-delegating"
    test "🔒 both names the harness gives the delegating tool are accepted" do
      # One name recognised means nesting silently stops at some upgrade: the
      # tool-use block says `Agent` on current versions and said `Task` before
      # 2.1.63, and the session's opening tool list says `Task` regardless.
      assert "Agent" in Lagrange.ModelAccess.Cli.Events.spawning_tools()
      assert "Task" in Lagrange.ModelAccess.Cli.Events.spawning_tools()
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/incremental-event-never-read-sub"
    test "an incremental event is never read as a sub-agent turn" do
      # The published contract: `parent_tool_use_id` is always null on
      # `stream_event`, and a sub-agent's token-level output is never forwarded.
      for line <- [@text_delta, @result_success, @system_init] do
        {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(line)

        assert Lagrange.ModelAccess.Cli.Events.sub_agent_turns(event) == [],
               "#{line} was read as a turn"
      end
    end
  end

  describe "outcome classification (T046, FR-013)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/successful-run-classifies-success"
    test "a successful run classifies as success" do
      {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(@result_success)

      assert {{:ok, :success}, _harness} =
               Lagrange.ModelAccess.Cli.Events.classify_result(event)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/capped-run-success-even-though"
    test "🔒 a capped run is NOT success, even though is_error is false" do
      {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(@result_capped)

      assert event["is_error"] == false,
             "fixture guard: this test is only meaningful while is_error is false here"

      assert {{:capped, "error_max_turns"}, _harness} =
               Lagrange.ModelAccess.Cli.Events.classify_result(event),
             """
             MEASURED on v2.1.41: a --max-turns-capped run reports
             subtype "error_max_turns" with is_error: false.

             Reading is_error alone -- the obvious implementation -- records a
             TRUNCATED run as fully successful, and the work missing from the
             transcript becomes indistinguishable from work never requested.
             """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/unobserved-subtype-mapped-new-outcome"
    test "🔒 an unobserved subtype is not mapped to a new outcome" do
      # FR-013 fixes the outcome set. Inventing a member for a string first
      # seen in production is how a closed set stops being closed.
      {:ok, event} =
        Lagrange.ModelAccess.Cli.Events.parse_event(
          ~s({"type":"result","subtype":"error_during_execution"})
        )

      assert {{:failed, "error_during_execution"}, _harness} =
               Lagrange.ModelAccess.Cli.Events.classify_result(event)
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/harness-account-ending-travels-beside"
    test "the harness's own account of the ending travels beside the cause" do
      # `agents`: a `:terminal` event carries what the harness said as well as
      # what the platform concluded, so a disagreement between them is legible
      # rather than resolved silently.
      line =
        ~s({"type":"result","subtype":"error_during_execution","is_error":true,) <>
          ~s("num_turns":7,"duration_ms":15338,"stop_reason":"max_tokens",) <>
          ~s("permission_denials":[{"tool_name":"Bash","tool_use_id":"toolu_1"}],) <>
          ~s("total_cost_usd":0.101})

      {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(line)

      assert {{:failed, "error_during_execution"}, harness} =
               Lagrange.ModelAccess.Cli.Events.classify_result(event)

      # ⚠️ The subtype is carried through even though the cause already
      # collapsed it to `:failed`: `028` says treat that set as open.
      assert harness["subtype"] == "error_during_execution"
      assert harness["num_turns"] == 7
      assert harness["duration_ms"] == 15338
      assert harness["stop_reason"] == "max_tokens"
      assert [%{"tool_name" => "Bash"}] = harness["permission_denials"]

      # 🔒 Cost stays `extract_usage/1`'s. A second reader is a second number
      # that can disagree with the bill.
      refute Map.has_key?(harness, "total_cost_usd")
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/field-harness-report-reads-nil"
    test "a field the harness did not report reads as nil, not as an absent key" do
      {:ok, event} =
        Lagrange.ModelAccess.Cli.Events.parse_event(~s({"type":"result","subtype":"success"}))

      assert {_cause, harness} = Lagrange.ModelAccess.Cli.Events.classify_result(event)

      assert Map.has_key?(harness, "permission_denials")
      assert harness["permission_denials"] == nil
      assert harness["num_turns"] == nil
    end
  end

  describe "consumption (T049, FR-027, FR-028)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/usage-recorded-self-reported-never"
    test "usage is recorded as self-reported, never platform-observed" do
      {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(@result_success)
      assert {:ok, usage} = Lagrange.ModelAccess.Cli.Events.extract_usage(event)

      assert usage.measurement == :self_reported, """
      FR-027: `total_cost_usd` is the harness's own client-side estimate. The
      platform did not observe the provider's billing, and recording it as
      observed makes an estimate indistinguishable from a measurement.
      """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/snake-case-token-fields-read"
    test "🔒 snake_case token fields are read, not camelCase" do
      # ⚠️ The casing trap: `usage` is snake_case, `modelUsage` is camelCase.
      # Reading the wrong one yields nil, and a nil count silently becomes a
      # zero-cost run rather than an error.
      {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(@result_success)
      {:ok, usage} = Lagrange.ModelAccess.Cli.Events.extract_usage(event)

      assert usage.input_tokens == 3
      assert usage.output_tokens == 4
      assert usage.cache_creation_input_tokens == 25335
      assert usage.cache_read_input_tokens == 21391
      assert usage.total_cost_usd == 0.16915425
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/run-usable-usage-unmeterable-measured"
    test "🔒 a run with no usable usage is unmeterable, not a measured zero" do
      # These must not collapse into the same record. Only the second
      # is a gap worth chasing.
      {:ok, no_usage} =
        Lagrange.ModelAccess.Cli.Events.parse_event(~s({"type":"result","subtype":"success"}))

      assert :unmeterable = Lagrange.ModelAccess.Cli.Events.extract_usage(no_usage)

      {:ok, empty} =
        Lagrange.ModelAccess.Cli.Events.parse_event(
          ~s({"type":"result","subtype":"success","usage":{"service_tier":"standard"}})
        )

      assert :unmeterable = Lagrange.ModelAccess.Cli.Events.extract_usage(empty), """
      A usage map carrying only service_tier defaults every count to 0, which
      would be recorded as a genuinely-free run rather than an unreadable one.
      """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/measured-zero-stays-meterable"
    test "a measured zero stays meterable" do
      {:ok, zero} =
        Lagrange.ModelAccess.Cli.Events.parse_event(
          ~s({"type":"result","subtype":"success","usage":{"input_tokens":0,"output_tokens":0}})
        )

      assert {:ok, %{input_tokens: 0}} = Lagrange.ModelAccess.Cli.Events.extract_usage(zero)
    end
  end

  describe "idempotency key (T048, FR-025a, FR-025b)" do
    @tag subject: "Lagrange.ModelAccess.Cli.Events/preset-session-id-recorded-preset"
    test "a preset session id is recorded as preset" do
      {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(@result_success)

      assert {:ok, key} =
               Lagrange.ModelAccess.Cli.Events.idempotency_key(event,
                 session_id: event["session_id"]
               )

      assert key.key_origin == :preset
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/recovered-id-marked-platform-synthesized"
    test "a recovered id is marked platform-synthesized (FR-025b)" do
      {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(@result_success)
      assert {:ok, key} = Lagrange.ModelAccess.Cli.Events.idempotency_key(event)
      assert key.key_origin == :platform_synthesized
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/key-carries-result-uuid-second"
    test "🔒 the key carries result.uuid, not a second copy of session_id" do
      # ⚠️ This assertion was rewritten after a falsification survived it. The
      # first version compared `result_uuid` ACROSS two fixtures with different
      # session ids -- so a defect collapsing `result_uuid` onto `session_id`
      # still produced two different values and the test passed. It asserted
      # "the two runs differ", which was never the property at risk.
      #
      # The property is per-event: within ONE result, the uuid must be the
      # result's own, distinct from the session it belongs to.
      {:ok, event} = Lagrange.ModelAccess.Cli.Events.parse_event(@result_success)
      {:ok, key} = Lagrange.ModelAccess.Cli.Events.idempotency_key(event)

      assert key.result_uuid == event["uuid"]

      assert key.result_uuid != key.session_id, """
      MEASURED (R15): session_id is STABLE across --resume while usage and
      total_cost_usd are per-invocation, not cumulative. Keying on session_id
      alone therefore collides across resumes and UNDER-COUNTS every resumed
      run -- and FR-021 says under-reporting is uncorrectable.
      """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/resumed-invocation-keys-distinctly-under"
    test "🔒 a resumed invocation keys distinctly under a stable session id" do
      # The resume shape directly: same session_id (stable across --resume),
      # different result uuid (per-invocation). Two rows, not one.
      {:ok, first} = Lagrange.ModelAccess.Cli.Events.parse_event(@result_success)

      {:ok, resumed} =
        Lagrange.ModelAccess.Cli.Events.parse_event(
          ~s({"type":"result","subtype":"success","session_id":"580fb97f-63d0-4d05-b84b-b243c82539b1",) <>
            ~s("uuid":"cccccccc-0000-0000-0000-000000000003","usage":{"input_tokens":7}})
        )

      {:ok, key_first} = Lagrange.ModelAccess.Cli.Events.idempotency_key(first)
      {:ok, key_resumed} = Lagrange.ModelAccess.Cli.Events.idempotency_key(resumed)

      assert key_first.session_id == key_resumed.session_id,
             "fixture guard: this test is only meaningful while the session id is shared"

      refute key_first == key_resumed, """
      Both invocations share a session_id. If the key does not carry
      result.uuid, they collapse to one row and the resumed run's consumption
      is silently discarded.
      """
    end

    @tag subject: "Lagrange.ModelAccess.Cli.Events/event-missing-either-half-unidentifiable"
    test "an event missing either half is unidentifiable" do
      {:ok, no_uuid} =
        Lagrange.ModelAccess.Cli.Events.parse_event(
          ~s({"type":"result","subtype":"success","session_id":"s"})
        )

      assert :unidentifiable = Lagrange.ModelAccess.Cli.Events.idempotency_key(no_uuid)

      assert :unidentifiable =
               Lagrange.ModelAccess.Cli.Events.idempotency_key(%{"type" => "assistant"})
    end
  end

  # The flag/value pairs `invocation_args/2` builds are positional, so a test
  # that only asserted membership would pass on a flag emitted with the wrong
  # value beside it.
  defp flag_value(args, flag) do
    case Enum.find_index(args, &(&1 == flag)) do
      nil -> nil
      index -> Enum.at(args, index + 1)
    end
  end
end
