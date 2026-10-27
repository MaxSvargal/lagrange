defmodule Lagrange.Engine.Roles.Model.HarnessWireTest do
  @moduledoc """
  The seam is graded as a *substitution*, not as a new decoder.

  `Lagrange.Engine.Roles.Model.Harness.Wire` replaced seven literal vendor-key
  reads spread across four modules (MEASURED, task 1.1 of
  `make-adding-an-agent-a-declaration`). The only interesting question about it
  is therefore whether it answers what those seven sites answered, for every
  line they used to see — not whether it is self-consistent. So each property
  below holds the **expression that was deleted** beside the call that replaced
  it and asserts the two agree, over generated harness lines.

  ## ⚠️ Substituted oracle: generated lines, not recorded ones

  Task 5.1 asks for a property "over recorded NDJSON fixtures". This repository
  records none — `git ls-files | grep -i ndjson` is empty, and every existing
  test hand-builds the lines it needs. Rather than record a corpus from a live
  harness (which needs the `:integration_cli` tier and a credential, and which
  would then be a fixture nobody could regenerate on CI), the corpus is
  generated from the shapes the decoder documents as MEASURED: the four event
  types `parse_event/1` calls out (`system`, `assistant`, `result`, `user`),
  the `stream_event` lines `block_deltas/1` reads, the `subtype: "success"` /
  `is_error: true` disagreement `classify_result/1` was written for, and the
  terminal with and without a usage map.

  What that substitution costs is coverage of a key this platform has never
  seen. What it buys is an oracle that runs in the ordinary suite, on every
  host, with no credential — and the seven replaced expressions are compared
  against, so a shape outside the generator is a shape neither side handles.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- one wire module reads the harness stream the same way for every consumer
  use ExUnitProperties

  setup do
    Lagrange.Engine.Test.bind(Lagrange.Engine.Harness, Lagrange.ModelAccess.EngineHarness)
  end

  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.ModelAccess.Cli.Events, as: Events

  describe "one line" do
    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/decodes-exactly-what-decoder-accepts"
    property "decodes exactly what the decoder accepts, and carries it verbatim" do
      check all(line <- ndjson_line()) do
        case Events.parse_event(line) do
          {:ok, parsed} ->
            assert {:ok, event} = Wire.decode(line)
            assert Wire.raw(event) == parsed

          {:error, :unparseable} ->
            assert {:error, :unparseable} = Wire.decode(line)
        end
      end
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/block-delta-path-decoder-s"
    property "the block-delta path is the decoder's, unchanged" do
      check all(raw <- harness_event()) do
        assert Events.block_deltas(Wire.raw(Wire.event(raw))) == Events.block_deltas(raw)
      end
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/names-init-line-exactly-where"
    property "names the init line exactly where the deleted pattern matched" do
      check all(raw <- harness_event()) do
        # `cli.ex:543` and `provenance.ex:179`, both deleted.
        deleted = match?(%{"type" => "system", "subtype" => "init"}, raw)
        assert Wire.init?(raw) == deleted
      end
    end
  end

  describe "a whole invocation" do
    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/finds-same-terminal-init-lines"
    property "finds the same terminal and init lines the deleted finds did" do
      check all(events <- list_of(harness_event(), max_length: 8)) do
        # `model.ex:494, 536, 537`, all deleted.
        assert raw_or_nil(Wire.result(events)) ==
                 Enum.find(events, &match?(%{"type" => "result"}, &1))

        assert raw_or_nil(Wire.init(events)) ==
                 Enum.find(events, &match?(%{"type" => "system", "subtype" => "init"}, &1))
      end
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/extracts-same-usage-account-model"
    property "extracts the same usage, account and model the deleted readers did" do
      check all(events <- list_of(harness_event(), max_length: 8)) do
        result = Enum.find(events, &match?(%{"type" => "result"}, &1))
        init = Enum.find(events, &match?(%{"type" => "system", "subtype" => "init"}, &1))

        assert Events.extract_usage(Wire.raw(Wire.result(events) || %{})) ==
                 Events.extract_usage(result || %{})

        assert Wire.model_ref(Wire.init(events), Wire.result(events)) ==
                 model_ref_from(init, result)

        assert Events.funding_source(Wire.raw(Wire.init(events) || %{}), :platform) ==
                 Events.funding_source(init || %{}, :platform)

        expected_account =
          case result do
            nil -> nil
            terminal -> elem(Events.classify_result(terminal), 1)
          end

        assert Wire.account(events) == expected_account
      end
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/reports-harness-s-own-failure"
    property "reports the harness's own failure exactly as `error_result?/1` did" do
      check all(events <- list_of(harness_event(), max_length: 8)) do
        # `cli.ex:707`, deleted.
        deleted =
          case Enum.find(events, &Events.result_event?/1) do
            %{"is_error" => true} -> true
            %{"subtype" => subtype} when is_binary(subtype) -> subtype != "success"
            _event -> false
          end

        assert Wire.failed?(events) == deleted
      end
    end
  end

  # ⚠️ Task 5.2's oracle. The driver used to hand its callers the harness's own
  # decoded lines --- bare maps --- and now hands them `%Harness.Event{}`.
  describe "the four consumers read a platform event as they read a raw line (5.2)" do
    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/metering-reads-same-usage-same"
    property "metering reads the same usage and the same funding source" do
      check all(events <- list_of(harness_event(), max_length: 8)) do
        before = events
        later = Enum.map(events, &Wire.event/1)

        assert Events.extract_usage(Wire.raw(Wire.result(before) || %{})) ==
                 Events.extract_usage(Wire.raw(Wire.result(later) || %{}))

        assert Events.funding_source(Wire.raw(Wire.init(before) || %{}), :platform) ==
                 Events.funding_source(Wire.raw(Wire.init(later) || %{}), :platform)
      end
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/transcript-reads-same-four-row"
    property "the transcript reads the same four row sources" do
      check all(raw <- harness_event()) do
        event = Wire.event(raw)

        assert Events.block_deltas(Wire.raw(raw)) == Events.block_deltas(Wire.raw(event))
        assert Events.tool_events(Wire.raw(raw)) == Events.tool_events(Wire.raw(event))
        assert Events.harness_events(Wire.raw(raw)) == Events.harness_events(Wire.raw(event))
        assert Events.sub_agent_turns(Wire.raw(raw)) == Events.sub_agent_turns(Wire.raw(event))
      end
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/terminal-cause-reads-same-ending"
    property "the terminal cause reads the same ending" do
      check all(events <- list_of(harness_event(), max_length: 8)) do
        later = Enum.map(events, &Wire.event/1)

        assert Wire.failed?(events) == Wire.failed?(later)
        assert Wire.account(events) == Wire.account(later)
        assert Wire.raw_result(events) == Wire.raw_result(later)
        assert raw_or_nil(Wire.result(events)) == raw_or_nil(Wire.result(later))
        assert Wire.reply_text(events) == Wire.reply_text(later)
      end
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/identity-reads-same-model-same"
    property "identity reads the same model and the same child version" do
      check all(events <- list_of(harness_event(), max_length: 8)) do
        later = Enum.map(events, &Wire.event/1)

        assert Wire.model_ref(Wire.init(events), Wire.result(events)) ==
                 Wire.model_ref(Wire.init(later), Wire.result(later))

        # The driver's own reader, which is `Wire.raw/1`-unwrapped at the call
        # site because S4 keeps the adapter's observations about the CLI in the
        # driver. MEASURED: handing it the struct instead reported `:unknown`
        # for every child and refused every invocation.
        assert Lagrange.ModelAccess.Cli.Provenance.child_reported_version(
                 Wire.raw(Wire.init(events) || %{})
               ) ==
                 Lagrange.ModelAccess.Cli.Provenance.child_reported_version(
                   Wire.raw(Wire.init(later) || %{})
                 )
      end
    end
  end

  # ⚠️ The one reader here with no deleted expression to be graded against:
  # nothing read `permission_denials` before, because nothing knew the field
  # existed. It is what made Studio run
  # `01a08ebe-e08d-79c8-a7f1-0b4247ac0a49` legible after the fact -- a Build
  # stage that finished green having written nothing, because the harness
  # refused its own tool calls and said `subtype: "success"` anyway.
  #
  # So these are examples rather than properties. The generator above builds no
  # denials, and teaching it to would make it the oracle for its own reader.
  describe "🔒 the refusals the harness reports on its own terminal line" do
    @denials [
      %{"tool_name" => "Bash", "tool_input" => %{"command" => "printenv | grep PATH"}},
      %{"tool_name" => "Write", "tool_input" => %{"file_path" => "priv/repo/migrations/x.exs"}}
    ]

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/carried-off-terminal-line-verbatim"
    test "are carried off the terminal line verbatim" do
      events = [
        %{"type" => "system", "subtype" => "init", "session_id" => "s-1"},
        %{
          "type" => "result",
          "subtype" => "success",
          "is_error" => false,
          "permission_denials" => @denials
        }
      ]

      assert Wire.permission_denials(events) == @denials

      # ⚠️ The line they arrive on says the invocation SUCCEEDED. Reading the
      # denials is the only way this platform can tell the two apart.
      refute Wire.failed?(events)
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/terminal-line-reports-none-reports"
    test "a terminal line that reports none reports none" do
      events = [%{"type" => "result", "subtype" => "success", "is_error" => false}]

      assert Wire.permission_denials(events) == []
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/absent-evidence-not-evidence-denial"
    test "🔒 absent evidence is not evidence of a denial" do
      # No terminal line at all -- the harness went quiet. A reader that
      # answered anything but `[]` here would turn every interrupted
      # invocation into a permission failure, which is a different defect with
      # a different fix.
      assert Wire.permission_denials([]) == []
      assert Wire.permission_denials([%{"type" => "assistant", "message" => %{}}]) == []
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/they-read-terminal-line-only"
    test "🔒 they are read from the terminal line only" do
      # MEASURED: the individual refusals arrive as ordinary `tool_result`
      # errors, which is why they went unnoticed -- an error inside an
      # assistant turn is an ordinary thing for a harness to report and
      # survive. The terminal line's summary is the evidence; a reader that
      # scanned every line would count retried calls the agent recovered from.
      events = [
        %{"type" => "user", "permission_denials" => @denials},
        %{"type" => "result", "subtype" => "success", "is_error" => false}
      ]

      assert Wire.permission_denials(events) == []
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/non-list-field-not-denial"
    test "a non-list field is not a denial list" do
      events = [%{"type" => "result", "subtype" => "success", "permission_denials" => "two"}]

      assert Wire.permission_denials(events) == []
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/read-same-through-decoded-events"
    test "read the same through decoded events as through raw lines (5.2)" do
      events = [
        %{"type" => "system", "subtype" => "init", "session_id" => "s-1"},
        %{"type" => "result", "subtype" => "success", "permission_denials" => @denials}
      ]

      assert Wire.permission_denials(Enum.map(events, &Wire.event/1)) ==
               Wire.permission_denials(events)
    end
  end

  describe "the disagreement the classifier was written for" do
    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/refusal-wearing-subtype-success-still"
    test "a refusal wearing `subtype: \"success\"` still reads as failed" do
      events = [%{"type" => "result", "subtype" => "success", "is_error" => true}]

      assert Wire.failed?(events)
      assert Wire.subtype(Wire.result(events)) == "success"
    end

    @tag subject: "Lagrange.Engine.Roles.Model.Harness.Wire/spawning-tool-list-names-agent"
    test "the spawning-tool list names the Agent tool" do
      assert "Agent" in Events.spawning_tools()
    end
  end

  # The reader deleted from `model.ex`, kept here as the oracle it is graded
  # against.
  defp model_ref_from(%{"model" => model}, _result) when is_binary(model), do: model

  defp model_ref_from(_init, %{"modelUsage" => usage}) when is_map(usage) do
    case Map.keys(usage) do
      [model | _] when is_binary(model) -> model
      _ -> nil
    end
  end

  defp model_ref_from(_init, _result), do: nil

  defp raw_or_nil(nil), do: nil
  defp raw_or_nil(event), do: Wire.raw(event)

  defp ndjson_line do
    one_of([
      map(harness_event(), &Jason.encode!/1),
      constant("not json at all"),
      constant(~s({"no_type": true})),
      constant("")
    ])
  end

  defp harness_event do
    one_of([
      init_event(),
      lifecycle_event(),
      result_event(),
      stream_event(),
      assistant_event(),
      user_event()
    ])
  end

  defp init_event do
    gen all(
          source <- member_of(["none", "ANTHROPIC_API_KEY", "/login managed key", nil]),
          model <- member_of(["claude-opus-5", "claude-sonnet-5", nil]),
          version <- member_of(["2.1.219", "2.1.238", nil])
        ) do
      %{"type" => "system", "subtype" => "init"}
      |> put_present("apiKeySource", source)
      |> put_present("model", model)
      |> put_present("claude_code_version", version)
    end
  end

  # ⚠️ A `system` line that is NOT the init line. Without it the generator
  # cannot tell `type: "system"` from `type: "system", subtype: "init"`, and an
  # `init?/1` that read only the first key would pass every property here.
  defp lifecycle_event do
    gen all(subtype <- member_of(Events.harness_subtypes() ++ ["something_new"])) do
      %{"type" => "system", "subtype" => subtype, "attempt" => 2}
    end
  end

  defp result_event do
    gen all(
          subtype <- member_of(["success", "error_max_turns", "error_during_execution", nil]),
          is_error <- member_of([true, false, nil]),
          usage <- one_of([constant(nil), usage_map()]),
          cost <- member_of([0.12, nil]),
          model_usage <- member_of([%{"claude-opus-5" => %{"inputTokens" => 3}}, nil])
        ) do
      %{"type" => "result"}
      |> put_present("subtype", subtype)
      |> put_present("is_error", is_error)
      |> put_present("usage", usage)
      |> put_present("total_cost_usd", cost)
      |> put_present("modelUsage", model_usage)
    end
  end

  defp usage_map do
    gen all(
          input <- integer(0..5000),
          output <- integer(0..5000)
        ) do
      %{"input_tokens" => input, "output_tokens" => output}
    end
  end

  defp stream_event do
    gen all(
          block <- member_of(["text_delta", "thinking_delta", "signature_delta"]),
          text <- string(:alphanumeric, max_length: 12)
        ) do
      %{
        "type" => "stream_event",
        "event" => %{
          "type" => "content_block_delta",
          "delta" => %{"type" => block, delta_key(block) => text}
        }
      }
    end
  end

  defp delta_key("thinking_delta"), do: "thinking"
  defp delta_key("signature_delta"), do: "signature"
  defp delta_key(_text_delta), do: "text"

  defp assistant_event do
    gen all(name <- member_of(["Agent", "Task", "Read"])) do
      %{
        "type" => "assistant",
        "message" => %{
          "content" => [%{"type" => "tool_use", "id" => "t1", "name" => name, "input" => %{}}]
        }
      }
    end
  end

  defp user_event do
    gen all(error <- member_of([true, false])) do
      %{
        "type" => "user",
        "message" => %{
          "content" => [
            %{"type" => "tool_result", "tool_use_id" => "t1", "is_error" => error}
          ]
        }
      }
    end
  end

  defp put_present(event, _key, nil), do: event
  defp put_present(event, key, value), do: Map.put(event, key, value)
end
