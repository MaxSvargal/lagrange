defmodule Lagrange.ModelAccess.DelegatedProtocolKitTest do
  @moduledoc """
  The delegated CLI's invocation and event contract, as properties over drawn
  options and envelopes plus one table of lines captured from `claude`.

  Experiment (kit-scale-1201, Part B): the same behaviours as
  `DelegatedProtocolTest`, one rung down the test ladder, because the kit has
  no companion for a pure decoder module.
  """

  # protects: Lagrange.ModelAccess.Cli.Args.invocation_args/2, Lagrange.ModelAccess.Cli.Events decoders

  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.ModelAccess.Cli.Args
  alias Lagrange.ModelAccess.Cli.Events

  # Lines captured verbatim from `claude` v2.1.41 (see DelegatedProtocolTest).
  @result_success ~s({"type":"result","subtype":"success","is_error":false,"duration_ms":4521,"num_turns":1,"session_id":"580fb97f-63d0-4d05-b84b-b243c82539b1","uuid":"53be5cb6-2b6c-46e4-8663-8f51790b6086","total_cost_usd":0.16915425,"usage":{"input_tokens":3,"output_tokens":4,"cache_creation_input_tokens":25335,"cache_read_input_tokens":21391,"service_tier":"standard"},"stop_reason":null})
  @result_capped ~s({"type":"result","subtype":"error_max_turns","is_error":false,"num_turns":2,"session_id":"a","uuid":"b","usage":{"input_tokens":10,"output_tokens":20}})
  @system_init ~s({"type":"system","subtype":"init","session_id":"s","model":"claude-opus-4-6","apiKeySource":"none","uuid":"f"})
  @text_delta ~s({"type":"stream_event","parent_tool_use_id":null,"session_id":"s","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"<div "}}})
  @thinking_delta ~s({"type":"stream_event","parent_tool_use_id":null,"event":{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"Let me check "}}})
  @signature_delta ~s({"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"EqQBCgIYAhIM1gbc"}}})
  @redacted ~s({"type":"stream_event","event":{"type":"content_block_start","index":0,"content_block":{"type":"redacted_thinking","data":"EvwB"}}})
  @parented_delta ~s({"type":"stream_event","parent_tool_use_id":"toolu_01Trik","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"inner"}}})
  @message_delta ~s({"type":"stream_event","event":{"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":463}}})
  @tool_input_delta ~s({"type":"stream_event","event":{"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\\"a\\":"}}})
  @assistant ~s({"type":"assistant","message":{"content":[{"type":"text","text":"<div "}],"usage":{"input_tokens":10}}})
  @api_retry ~s({"type":"system","subtype":"api_retry","attempt":2,"maxRetries":10,"delayMs":1600,"error":"Overloaded"})
  @compact ~s({"type":"system","subtype":"compact_boundary","compact_metadata":{"trigger":"auto","pre_tokens":154000}})
  @hook ~s({"type":"system","subtype":"hook_started","hook_name":"PreToolUse"})
  @thinking_tokens ~s({"type":"system","subtype":"thinking_tokens","estimated_tokens":300,"estimated_tokens_delta":50})
  @sub_assistant ~s({"type":"assistant","parent_tool_use_id":"toolu_parent","message":{"role":"assistant","content":[{"type":"text","text":"I read the file."}]}})
  @sub_user ~s({"type":"user","parent_tool_use_id":"toolu_parent","message":{"role":"user","content":[{"type":"text","text":"and now summarise"}]}})
  @marker "[reasoning withheld: the provider redacted this block]"

  # {captured line, decoder, expected answer}: the casing and shape traps.
  @captured [
    {@text_delta, :block_deltas, [{"text", "<div "}]},
    {@thinking_delta, :block_deltas, [{"thinking", "Let me check "}]},
    {@signature_delta, :block_deltas, []},
    {@redacted, :block_deltas, [{"redacted_thinking", @marker}]},
    {@parented_delta, :block_deltas, [{"text", "inner"}]},
    {@message_delta, :block_deltas, []},
    {@tool_input_delta, :block_deltas, []},
    {@assistant, :block_deltas, []},
    {@hook, :harness_events, []},
    {@api_retry, :harness_events,
     [
       {:harness_event, "api_retry",
        %{"attempt" => 2, "maxRetries" => 10, "delayMs" => 1600, "error" => "Overloaded"}}
     ]},
    {@compact, :harness_events,
     [
       {:harness_event, "compact_boundary",
        %{"compact_metadata" => %{"trigger" => "auto", "pre_tokens" => 154_000}}}
     ]},
    {@thinking_tokens, :deliberating?, true},
    {@api_retry, :deliberating?, false},
    {@sub_assistant, :sub_agent_turns, [{"toolu_parent", "assistant", "I read the file."}]},
    {@sub_user, :sub_agent_turns, [{"toolu_parent", "user", "and now summarise"}]},
    {@text_delta, :sub_agent_turns, []},
    {@result_success, :classify_cause, {:ok, :success}},
    {@result_capped, :classify_cause, {:capped, "error_max_turns"}},
    {@result_success, :result_event?, true},
    {@system_init, :result_event?, false},
    {@result_success, :extract_usage,
     {:ok,
      %{
        measurement: :self_reported,
        input_tokens: 3,
        output_tokens: 4,
        cache_creation_input_tokens: 25_335,
        cache_read_input_tokens: 21_391,
        total_cost_usd: 0.16915425
      }}}
  ]

  describe "captured lines" do
    for {{line, decoder, expected}, index} <- Enum.with_index(@captured) do
      @tag captured: index
      @tag subject: "Lagrange.ModelAccess.DelegatedProtocol/captured-#{index}"
      test "#{index}: #{decoder} of #{String.slice(line, 0, 60)}" do
        assert decode(unquote(decoder), unquote(line)) == unquote(Macro.escape(expected))
      end
    end

    @tag subject:
           "Lagrange.ModelAccess.DelegatedProtocol/the-opening-report-travels-under-its-subtype-parse-is-open-o"
    test "the opening report travels under its subtype; parse is open over type" do
      assert [{:harness_event, "init", %{"model" => "claude-opus-4-6"} = fields}] =
               decode(:harness_events, @system_init)

      refute Map.has_key?(fields, "subtype")
      assert {:ok, %{"type" => "user"}} = Events.parse_event(~s({"type":"user"}))
      assert {:error, :unparseable} = Events.parse_event("Loading CA store...")
      assert {:error, :unparseable} = Events.parse_event(~s({"no":"type"}))
      assert {:error, :unparseable} = Events.parse_event("")
      assert ~w(Agent Task) -- Events.spawning_tools() == []
      refute "api_error" in Events.harness_subtypes()
    end
  end

  describe "invocation" do
    @tag subject:
           "Lagrange.ModelAccess.DelegatedProtocol/argv-is-the-stream-json-contract-whatever-the-options"
    property "argv is the stream-json contract, whatever the options" do
      check all(prompt <- prompt(), opts <- invocation_opts()) do
        args = Args.invocation_args(prompt, opts)
        pins = Args.pinned_config_args(opts)

        assert flag_value(args, "--output-format") == "stream-json"
        assert ~w(--verbose --include-partial-messages --forward-subagent-text) -- args == []
        refute "--cwd" in args
        assert List.last(args) == "-p"
        refute prompt in args
        refute "--include-partial-messages" in pins or "--forward-subagent-text" in pins
        assert infix?(args, pins)

        assert flag_value(args, "--max-turns") == expected_turns(opts[:max_turns])
        assert flag_value(args, "--max-budget-usd") == expected_budget(opts[:max_budget_usd])
        assert flag_value(args, "--permission-mode") == expected_mode(opts)
        assert flag_value(pins, "--permission-mode") == expected_mode(opts)
        assert Args.permission_mode(opts) == (expected_mode(opts) || false)
      end
    end
  end

  describe "decoding untrusted envelopes" do
    @tag subject:
           "Lagrange.ModelAccess.DelegatedProtocol/no-envelope-makes-a-decoder-raise-and-the-readers-stay-disjo"
    property "no envelope makes a decoder raise, and the readers stay disjoint" do
      check all(envelope <- envelope(), max_runs: 400) do
        deltas = Events.block_deltas(envelope)
        tools = Events.tool_events(envelope)

        assert is_list(Events.harness_events(envelope))
        assert is_list(Events.sub_agent_turns(envelope))
        assert is_boolean(Events.deliberating?(envelope))
        refute deltas != [] and tools != []

        for {block, text} <- deltas do
          assert block in Events.blocks() and is_binary(text) and text != ""
        end

        if envelope["type"] == "stream_event", do: assert(Events.sub_agent_turns(envelope) == [])

        assert Events.deliberating?(envelope) ==
                 (envelope["type"] == "system" and envelope["subtype"] == "thinking_tokens")

        if envelope["type"] == "result" do
          assert {_cause, %{} = harness} = Events.classify_result(envelope)
          refute Map.has_key?(harness, "total_cost_usd")

          assert Events.extract_usage(envelope) == :unmeterable or
                   match?({:ok, _}, Events.extract_usage(envelope))

          assert {:ok, _} = Events.idempotency_key(envelope) |> ok_or_unidentifiable()
        end
      end
    end

    @tag subject:
           "Lagrange.ModelAccess.DelegatedProtocol/a-delta-s-text-is-carried-byte-for-byte-under-its-block-pare"
    property "a delta's text is carried byte for byte under its block, parent or not" do
      check all(
              kind <-
                member_of([
                  {"text_delta", "text", "text"},
                  {"thinking_delta", "thinking", "thinking"}
                ]),
              text <- string(:utf8, max_length: 40),
              parent <- one_of([constant(nil), string(:alphanumeric, min_length: 1)])
            ) do
        {delta, field, block} = kind

        line =
          Jason.encode!(%{
            "type" => "stream_event",
            "parent_tool_use_id" => parent,
            "event" => %{
              "type" => "content_block_delta",
              "delta" => %{"type" => delta, field => text}
            }
          })

        expected = if text == "", do: [], else: [{block, text}]
        assert decode(:block_deltas, line) == expected
      end
    end

    @tag subject:
           "Lagrange.ModelAccess.DelegatedProtocol/a-system-subtype-is-a-lifecycle-row-only-when-it-is-in-the-c"
    property "a system subtype is a lifecycle row only when it is in the closed set" do
      check all(
              subtype <-
                one_of([
                  member_of(Events.harness_subtypes()),
                  member_of(~w(hook_started api_error weather_report)),
                  string(:alphanumeric)
                ]),
              fields <- map_of(string(:alphanumeric, min_length: 1), integer(), max_length: 4)
            ) do
        event = Map.merge(fields, %{"type" => "system", "subtype" => subtype})

        expected =
          if subtype in Events.harness_subtypes(),
            do: [{:harness_event, subtype, Map.drop(event, ["type", "subtype"])}],
            else: []

        assert Events.harness_events(event) == expected
        assert Events.harness_events(%{event | "type" => "assistant"}) == []
      end
    end
  end

  describe "labels and sub-agent turns" do
    @tag subject:
           "Lagrange.ModelAccess.DelegatedProtocol/a-label-is-the-trimmed-text-after-a-leading-marker-at-most-6"
    property "a label is the trimmed text after a leading marker, at most 60 graphemes" do
      check all(
              rest <- string(:printable, max_length: 120),
              prefix <- member_of(["» ", "»", "said » ", ""])
            ) do
        label = Events.tool_label(prefix <> rest)

        cond do
          not String.starts_with?(prefix <> rest, "» ") -> assert label == nil
          String.trim(after_marker(prefix <> rest)) == "" -> assert label == nil
          true -> assert label == String.slice(String.trim(after_marker(prefix <> rest)), 0, 60)
        end
      end
    end

    @tag subject:
           "Lagrange.ModelAccess.DelegatedProtocol/only-the-tool-use-right-after-a-closing-label-line-is-named"
    property "only the tool_use right after a closing label line is named" do
      check all(
              lines <- list_of(string(:alphanumeric), max_length: 3),
              last <-
                one_of([
                  map(string(:alphanumeric, min_length: 1), &("» " <> &1)),
                  constant("» "),
                  constant("»tight"),
                  string(:alphanumeric)
                ])
            ) do
        text = Enum.join(lines ++ [last], "\n")
        content = [%{"type" => "text", "text" => text}, use_block("t1"), use_block("t2")]

        assert [first, second] =
                 Events.tool_events(%{
                   "type" => "assistant",
                   "message" => %{"content" => content}
                 })

        assert Map.get(first, :label) == Events.tool_label(last)
        refute Map.has_key?(second, :label)

        refute Map.has_key?(
                 hd(
                   Events.tool_events(
                     envelope_of([%{"type" => "text", "text" => text <> "\n"}, use_block("t")])
                   )
                 ),
                 :label
               )
      end
    end

    @tag subject:
           "Lagrange.ModelAccess.DelegatedProtocol/a-turn-is-a-parented-assistant-or-user-message-s-text-never"
    property "a turn is a parented assistant or user message's text, never empty" do
      check all(
              role <- member_of(["assistant", "user", "stream_event", "system"]),
              parent <-
                one_of([constant(nil), constant(""), string(:alphanumeric, min_length: 1)]),
              texts <- list_of(string(:alphanumeric), max_length: 3),
              tool? <- boolean()
            ) do
        blocks =
          Enum.map(texts, &%{"type" => "text", "text" => &1}) ++
            if(tool?, do: [use_block("t")], else: [])

        event = %{
          "type" => role,
          "parent_tool_use_id" => parent,
          "message" => %{"content" => blocks}
        }

        text = Enum.join(texts, "\n")

        expected =
          if role in ["assistant", "user"] and parent not in [nil, ""] and text != "",
            do: [{parent, role, text}],
            else: []

        assert Events.sub_agent_turns(event) == expected
      end
    end
  end

  describe "the terminal event" do
    @tag subject:
           "Lagrange.ModelAccess.DelegatedProtocol/the-cause-comes-from-the-subtype-and-the-harness-account-tra"
    property "the cause comes from the subtype and the harness account travels beside it" do
      check all(
              subtype <-
                one_of([
                  member_of(
                    ~w(success error_max_turns error_max_budget_usd error_during_execution)
                  ),
                  string(:alphanumeric, min_length: 1)
                ]),
              account <-
                fixed_map(%{
                  "num_turns" => one_of([constant(nil), integer()]),
                  "duration_ms" => integer(),
                  "stop_reason" => one_of([constant(nil), string(:alphanumeric)]),
                  "permission_denials" =>
                    one_of([
                      constant(nil),
                      list_of(map_of(string(:alphanumeric), string(:alphanumeric), max_length: 2),
                        max_length: 2
                      )
                    ])
                }),
              cost <- float(min: 0.0, max: 5.0)
            ) do
        event =
          Map.merge(account, %{
            "type" => "result",
            "subtype" => subtype,
            "is_error" => false,
            "total_cost_usd" => cost
          })

        {cause, harness} = Events.classify_result(event)

        assert cause ==
                 (case subtype do
                    "success" ->
                      {:ok, :success}

                    capped when capped in ~w(error_max_turns error_max_budget_usd) ->
                      {:capped, capped}

                    other ->
                      {:failed, other}
                  end)

        assert harness == Map.put(account, "subtype", subtype)
      end
    end

    @tag subject:
           "Lagrange.ModelAccess.DelegatedProtocol/usage-is-self-reported-snake-case-counts-and-an-empty-readin"
    property "usage is self-reported snake_case counts, and an empty reading is unmeterable" do
      fields = ~w(input_tokens output_tokens cache_creation_input_tokens cache_read_input_tokens)

      check all(
              drawn <-
                fixed_list(
                  Enum.map(
                    fields,
                    &one_of([constant(nil), tuple({constant(&1), integer(0..100_000)})])
                  )
                ),
              camel? <- boolean(),
              cost <- one_of([constant(nil), float(min: 0.0, max: 5.0)])
            ) do
        counts = drawn |> Enum.reject(&is_nil/1) |> Map.new()
        usage = Map.put(counts, "service_tier", "standard")
        usage = if camel?, do: Map.put(usage, "inputTokens", 99), else: usage

        event = %{
          "type" => "result",
          "subtype" => "success",
          "usage" => usage,
          "total_cost_usd" => cost
        }

        if counts == %{} do
          assert Events.extract_usage(event) == :unmeterable
        else
          assert {:ok, reading} = Events.extract_usage(event)
          assert reading.measurement == :self_reported
          assert reading.total_cost_usd == cost

          for field <- fields,
              do: assert(Map.fetch!(reading, String.to_atom(field)) == Map.get(counts, field, 0))
        end
      end
    end

    @tag subject:
           "Lagrange.ModelAccess.DelegatedProtocol/the-key-is-session-id-plus-the-result-s-own-uuid-origin-by-t"
    property "the key is session id plus the result's own uuid, origin by the preset" do
      check all(
              session <- one_of([constant(nil), string(:alphanumeric, min_length: 1)]),
              uuid <- one_of([constant(nil), string(:alphanumeric, min_length: 1)]),
              preset <- member_of([:none, :same, :other])
            ) do
        event = %{"type" => "result", "session_id" => session, "uuid" => uuid}

        opts =
          %{
            none: [],
            same: [session_id: session],
            other: [session_id: "other-" <> to_string(session)]
          }[preset]

        if is_nil(session) or is_nil(uuid) do
          assert Events.idempotency_key(event, opts) == :unidentifiable
        else
          origin = if preset == :same, do: :preset, else: :platform_synthesized

          assert {:ok, %{session_id: ^session, result_uuid: ^uuid, key_origin: ^origin}} =
                   Events.idempotency_key(event, opts)
        end

        assert Events.idempotency_key(%{event | "type" => "assistant"}) == :unidentifiable
      end
    end
  end

  defp decode(:classify_cause, line),
    do: line |> decode_event() |> Events.classify_result() |> elem(0)

  defp decode(:extract_usage, line) do
    {:ok, usage} = line |> decode_event() |> Events.extract_usage()

    {:ok,
     Map.take(usage, [
       :measurement,
       :input_tokens,
       :output_tokens,
       :cache_creation_input_tokens,
       :cache_read_input_tokens,
       :total_cost_usd
     ])}
  end

  defp decode(decoder, line), do: apply(Events, decoder, [decode_event(line)])

  defp decode_event(line) do
    {:ok, event} = Events.parse_event(line)
    event
  end

  defp ok_or_unidentifiable(:unidentifiable), do: {:ok, :unidentifiable}
  defp ok_or_unidentifiable({:ok, key}), do: {:ok, key}

  defp after_marker("» " <> rest), do: rest

  defp use_block(id), do: %{"type" => "tool_use", "id" => id, "name" => "Read", "input" => %{}}
  defp envelope_of(content), do: %{"type" => "assistant", "message" => %{"content" => content}}

  defp expected_turns(n) when is_integer(n) and n > 0, do: Integer.to_string(n)
  defp expected_turns(_n), do: nil
  defp expected_budget(n) when is_number(n) and n > 0, do: to_string(n)
  defp expected_budget(_n), do: nil

  defp expected_mode(opts) do
    case Keyword.fetch(opts, :permission_mode) do
      :error -> "bypassPermissions"
      {:ok, false} -> nil
      {:ok, mode} -> to_string(mode)
    end
  end

  defp flag_value(args, flag) do
    case Enum.find_index(args, &(&1 == flag)) do
      nil -> nil
      index -> Enum.at(args, index + 1)
    end
  end

  defp infix?(list, part),
    do: Enum.any?(0..length(list), &(Enum.slice(list, &1, length(part)) == part))

  # Generators.

  defp prompt, do: map(string(:printable, max_length: 60), &("prompt: " <> &1))

  defp invocation_opts do
    optional = [
      max_turns: one_of([integer(-3..50), constant("notanumber"), float(min: 0.5, max: 9.0)]),
      max_budget_usd: one_of([integer(-1..3), float(min: -1.0, max: 9.0), constant("1.5")]),
      permission_mode:
        member_of([false, "acceptEdits", "bypassPermissions", :plan, "unknownMode"]),
      cd: constant("/tmp")
    ]

    optional
    |> Enum.map(fn {key, gen} -> one_of([constant([]), map(gen, &[{key, &1}])]) end)
    |> fixed_list()
    |> map(&List.flatten/1)
  end

  defp json do
    scalar = one_of([constant(nil), boolean(), integer(), string(:printable, max_length: 8)])

    tree(scalar, fn child ->
      one_of([
        list_of(child, max_length: 3),
        map_of(string(:alphanumeric, max_length: 5), child, max_length: 3)
      ])
    end)
  end

  defp text_or_json, do: one_of([string(:utf8, max_length: 8), json()])

  defp inner do
    one_of([
      json(),
      fixed_map(%{
        "type" =>
          member_of(
            ~w(content_block_delta content_block_start content_block_stop message_delta message_start)
          ),
        "delta" =>
          one_of([
            json(),
            fixed_map(%{
              "type" => member_of(~w(text_delta thinking_delta signature_delta input_json_delta)),
              "text" => text_or_json(),
              "thinking" => text_or_json()
            })
          ]),
        "content_block" =>
          one_of([
            json(),
            fixed_map(%{
              "type" => member_of(~w(tool_use redacted_thinking text)),
              "id" => text_or_json(),
              "name" => text_or_json()
            })
          ])
      })
    ])
  end

  defp block do
    one_of([
      json(),
      fixed_map(%{
        "type" => member_of(~w(text tool_use tool_result)),
        "text" => text_or_json(),
        "id" => text_or_json(),
        "name" => text_or_json(),
        "tool_use_id" => text_or_json(),
        "content" =>
          one_of([text_or_json(), constant("EPERM: operation not permitted, open '/x'")]),
        "is_error" => json()
      })
    ])
  end

  defp envelope do
    fixed_map(%{
      "type" =>
        one_of([
          member_of(["stream_event", "system", "assistant", "user", "result", "hook", nil, 7]),
          json()
        ]),
      "subtype" =>
        one_of([
          member_of([
            "init",
            "api_retry",
            "compact_boundary",
            "hook_started",
            "thinking_tokens",
            "success",
            "error_max_turns",
            "",
            nil,
            %{}
          ]),
          json()
        ]),
      "event" => inner(),
      "message" =>
        one_of([
          json(),
          fixed_map(%{
            "content" =>
              one_of([json(), string(:utf8, max_length: 8), list_of(block(), max_length: 3)])
          })
        ]),
      "parent_tool_use_id" =>
        one_of([constant(nil), constant(""), string(:alphanumeric, max_length: 6), json()]),
      "usage" =>
        one_of([
          json(),
          fixed_map(%{
            "input_tokens" => json(),
            "output_tokens" => json(),
            "service_tier" => json()
          })
        ]),
      "is_error" => json(),
      "result" =>
        one_of([json(), constant("API Error: 429 slow down"), constant("API Error: 999")]),
      "session_id" => json(),
      "uuid" => json()
    })
  end
end
