defmodule Lagrange.ModelAccess.Cli.Events do
  @moduledoc """
  What the harness printed, turned into events, outcomes and usage.

  Everything here reads the child's own stdout, which is untrusted input, so
  every function answers with a named unavailability rather than a plausible
  value when the output does not say.

  Other callers of the CLI reuse this parser, so the module is named for the
  CLI's stream rather than the backend. One event format from one CLI: no
  behaviour, callback or dispatch.
  """
  @moduledoc tier: :public

  alias Lagrange.ModelAccess.Backend
  alias Lagrange.ModelAccess.Bounds
  alias Lagrange.ModelAccess.Cli.Env
  alias Lagrange.ModelAccess.Funding
  alias Lagrange.ModelAccess.InvocationIdentity
  alias Lagrange.ModelAccess.Usage

  @doc """
  Splits accumulated output into complete lines and a held remainder.

  The remainder is not capped (unlike `MuonTrap.Daemon`'s buffer), so a
  line spanning any number of chunks reassembles intact.

  Returns `{complete_lines, remainder}`. A trailing newline yields an empty
  remainder; anything else is held for the next chunk.
  """
  @spec split_lines(binary()) :: {[binary()], binary()}
  def split_lines(data) when is_binary(data) do
    case String.split(data, "\n") do
      [only] -> {[], only}
      parts -> {Enum.drop(parts, -1), List.last(parts)}
    end
  end

  @doc """
  Acknowledges `byte_count` bytes back to the wrapper.

  Required: the wrapper stops sending after one stdio window of
  unacknowledged bytes, which would look like a silent harness.
  """
  @spec acknowledge(port(), pos_integer()) :: :ok
  def acknowledge(port, byte_count) when byte_count > 0 do
    MuonTrap.Port.report_bytes_handled(port, byte_count)
  end

  def acknowledge(_port, 0), do: :ok

  @doc """
  The funding source for a run, read from the harness's `system/init` event.

  The CLI's `apiKeySource` says where it got its credential.
  `"ANTHROPIC_API_KEY"` is the platform's key channel and is attributed to
  whichever of platform or tenant `injected_as` names. `"none"` is a present
  string meaning no API key was used: subscription auth, unless `injected`
  shows the platform put its OAuth token into this launch, in which case that
  token funded the run and it is attributed like the key (`metering/FR-030`).

  `injected` is the credential variable names the launch carried. Returns
  `:unknown` when the field is absent: a guessed funding source would be
  indistinguishable from an observed one.
  """
  @spec funding_source(map(), Funding.injected_as(), [String.t()]) :: Funding.source()
  def funding_source(event, injected_as \\ :platform, injected \\ [])

  def funding_source(%{"type" => "system", "subtype" => "init"} = event, injected_as, injected) do
    case Map.get(event, "apiKeySource") do
      "ANTHROPIC_API_KEY" -> injected_as
      "none" -> none_source(injected_as, injected)
      # A credential the harness held itself; billing a tenant for it would be wrong.
      source when is_binary(source) -> :harness_supplied
      _absent -> Funding.unknown()
    end
  end

  def funding_source(_event, _injected_as, _injected), do: Funding.unknown()

  defp none_source(injected_as, injected) do
    if Env.oauth_token_env_name() in injected, do: injected_as, else: :unfunded
  end

  @doc """
  The stdio flow-control window the wrapper is launched with, in bytes.

  muontrap's default, not overridden here. Stated because
  `no_output_deadline/3` needs it to tell two silences apart.
  """
  @spec stdio_window_bytes() :: pos_integer()
  def stdio_window_bytes, do: 10_240

  @doc """
  The no-output deadline, in milliseconds.

  Owned by `Lagrange.ModelAccess.Bounds`; delegated so the driver reads it
  through this module and `no_output_deadline/3` can use it as a default.
  """
  @spec no_output_deadline_ms() :: pos_integer()
  defdelegate no_output_deadline_ms(), to: Bounds

  @doc """
  Decides whether a silence is the harness's or ours.

  Takes the milliseconds since the last byte arrived and the bytes received but
  not yet acknowledged, and returns one of:

    * `:running` -- the deadline has not elapsed
    * `{:expired, :unresponsive}` -- the harness produced nothing in time
    * `{:expired, :reader_stalled}` -- the deadline elapsed while this module
      was holding the wrapper's entire flow-control window unacknowledged

  A stalled reader and an unresponsive harness look identical (bytes stop, the
  process stays alive); the unacknowledged count separates them so the
  recorded reason does not blame the harness for our bug. Both terminate.

  The threshold is the full window: below it the wrapper still has credit and
  is polling, so the silence is genuinely the harness's.
  """
  @spec no_output_deadline(non_neg_integer(), non_neg_integer(), keyword()) ::
          :running | {:expired, :unresponsive | :reader_stalled}
  def no_output_deadline(idle_ms, unacknowledged_bytes, opts \\ [])
      when is_integer(idle_ms) and idle_ms >= 0 and
             is_integer(unacknowledged_bytes) and unacknowledged_bytes >= 0 do
    deadline = Keyword.get(opts, :deadline_ms, no_output_deadline_ms())

    cond do
      idle_ms < deadline -> :running
      unacknowledged_bytes >= stdio_window_bytes() -> {:expired, :reader_stalled}
      true -> {:expired, :unresponsive}
    end
  end

  @doc """
  The `t:Lagrange.ModelAccess.Backend.outcome/0` a deadline expiry maps to.

  Both expiries terminate and both are `:unresponsive`, since the outcome set
  has no member for "our reader stalled". The distinction survives in
  `expiry_detail/1`, which is what an operator reads.
  """
  @spec expiry_outcome({:expired, atom()}) :: Backend.outcome()
  def expiry_outcome({:expired, _reason}), do: :unresponsive

  @doc """
  The operator-facing detail for a deadline expiry.

  Both expiries share one outcome, so this text is what tells "investigate the
  harness" apart from "this platform has a bug".
  """
  @spec expiry_detail({:expired, atom()}) :: String.t()
  def expiry_detail({:expired, :unresponsive}),
    do: "the backend process produced no output within the stated deadline"

  def expiry_detail({:expired, :reader_stalled}),
    do:
      "no output within the stated deadline while the full stdio window was " <>
        "unacknowledged -- the wrapper stopped polling because this platform " <>
        "did not acknowledge received bytes, not because the harness went quiet"

  # Names for the signals a confined harness actually dies of, so exit status
  # 137 is not misread as an application exit code. Not exhaustive: an unknown
  # number reads "signal 31".
  @signal_names %{
    1 => "SIGHUP",
    2 => "SIGINT",
    3 => "SIGQUIT",
    6 => "SIGABRT",
    9 => "SIGKILL",
    11 => "SIGSEGV",
    13 => "SIGPIPE",
    15 => "SIGTERM",
    24 => "SIGXCPU",
    25 => "SIGXFSZ"
  }

  # What an unauthenticated harness prints; unclassified it would surface as a
  # JSON decode error. Matched on the harness's own phrases, never a word like
  # "auth", so a model writing the word cannot fail a run.
  @unauthenticated_markers ["Not logged in", "Please run /login", "Invalid API key"]

  # `E2BIG`: `execve` refused the argument list, so the child never ran and
  # wrote nothing. Exit 7 alone is ambiguous, so the clause also requires empty
  # output.
  @argument_list_too_long 7

  @doc """
  Names a post-launch harness failure from what the driver already collected.

  A pure function over an exit status and the child's (already redacted)
  output. Returns `:unnamed` when nothing here explains the failure, so the
  caller keeps its existing name for it.

  Output beats status: a child denied a path and then killed shows both, and
  the denial is the cause. The returned map is merged into the driver's
  failure detail.
  """
  @spec harness_failure(integer() | nil, String.t() | nil) ::
          {:not_authenticated
           | :confinement_denied
           | :killed_by_signal
           | :invocation_too_large, map()}
          | :unnamed
  def harness_failure(status, output) do
    cond do
      unauthenticated?(output) -> {:not_authenticated, unauthenticated_detail()}
      denied_path(output) -> {:confinement_denied, denial_detail(denied_path(output))}
      signal_number(status) -> {:killed_by_signal, signal_detail(signal_number(status))}
      oversized_invocation?(status, output) -> {:invocation_too_large, oversized_detail()}
      true -> :unnamed
    end
  end

  # Named so an empty run is not reported as a child that stopped talking.
  # `Cli.Args.invocation_args/2` normally refuses an oversized invocation
  # first; this names an `E2BIG` that arrived another way.
  defp oversized_invocation?(@argument_list_too_long, output), do: output in [nil, ""]
  defp oversized_invocation?(_status, _output), do: false

  defp oversized_detail do
    %{
      remedy:
        "the operating system refused the invocation as too large (E2BIG, exit status " <>
          "#{@argument_list_too_long}): the child never started, which is why it produced " <>
          "no output and no terminal event. ⚠️ This is not a harness that went quiet. Look " <>
          "at the size of the argument list this platform composed -- and note that moving " <>
          "the instruction off the argument list does not fix it, because the same bytes " <>
          "are then refused by the model"
    }
  end

  defp unauthenticated?(output) when is_binary(output),
    do: Enum.any?(@unauthenticated_markers, &String.contains?(output, &1))

  defp unauthenticated?(_output), do: false

  defp unauthenticated_detail do
    %{
      remedy:
        "the agent CLI is not authenticated on this host. Run its login flow, or " <>
          "supply a credential to the invocation; nothing about the run itself is wrong"
    }
  end

  # The path is captured so an operator knows which rule to look at.
  @denial ~r/EPERM: operation not permitted(?:, (?<op>\w+) '(?<path>[^']*)')?/

  # The shapes a shell reports a denied path in (no `EPERM:` prefix):
  #
  #   zsh:     `(eval):1: operation not permitted: /tmp/check1.txt`
  #   /bin/sh: `/bin/sh: /tmp/check1.txt: Operation not permitted`
  #
  # A bare "permission denied" is not matched: a chmod refusal is not a
  # confinement denial.
  @shell_denials [
    ~r/operation not permitted: (?<path>[^\s]+)/i,
    ~r/(?<path>\/[^\s:]+): operation not permitted/i
  ]

  @doc """
  What one piece of captured output says about a path the confinement refused,
  or `nil` when it says nothing about one.

  Returns the same map `harness_failure/2` merges for `:confinement_denied`:
  `:denied_path`, `:denied_operation` and a `:remedy`. Exported so a single
  tool result is worded the same way as a whole run's output.
  """
  @spec denial(term()) :: map() | nil
  def denial(output) do
    case denied_path(output) do
      nil -> nil
      captured -> denial_detail(captured)
    end
  end

  defp denied_path(output) when is_binary(output) do
    case Regex.named_captures(@denial, output) do
      nil -> shell_denial(output)
      captures -> {captures["op"], captures["path"]}
    end
  end

  # A tool result's content: a list of blocks, a bare string, or an unknown
  # shape, which answers "no denial" rather than raising.
  defp denied_path(blocks) when is_list(blocks) do
    blocks
    |> Enum.flat_map(fn
      %{"text" => text} when is_binary(text) -> [text]
      text when is_binary(text) -> [text]
      _other -> []
    end)
    |> Enum.find_value(&denied_path/1)
  end

  defp denied_path(_output), do: nil

  defp shell_denial(output) do
    Enum.find_value(@shell_denials, fn pattern ->
      case Regex.named_captures(pattern, output) do
        nil -> nil
        captures -> {nil, captures["path"]}
      end
    end)
  end

  defp denial_detail({op, path}) do
    %{
      denied_path: blank_to_nil(path),
      denied_operation: blank_to_nil(op),
      remedy:
        "the sandbox denied the harness a path it needs" <>
          if(blank_to_nil(path), do: ": #{path}", else: "") <>
          ". ⚠️ Naming the denial is not permission to widen the confinement -- " <>
          "sandbox boundaries are a separate, human-authored decision"
    }
  end

  defp blank_to_nil(""), do: nil
  defp blank_to_nil(value), do: value

  # 128 + N is the shell's convention for a signalled child; the upper bound
  # keeps larger exit codes from reading as signals that do not exist.
  defp signal_number(status) when is_integer(status) and status > 128 and status <= 128 + 64,
    do: status - 128

  defp signal_number(_status), do: nil

  defp signal_detail(signal) do
    name = Map.get(@signal_names, signal, "signal #{signal}")

    %{
      signal: signal,
      signal_name: name,
      remedy:
        "the harness was killed by #{name} (exit status #{signal + 128} is 128 + " <>
          "#{signal}). It did not choose to stop; look at what killed it -- a resource " <>
          "limit, an operator, or this platform's own cancellation"
    }
  end

  @doc """
  Parses one streamed JSON line into an event, or `:ignore`.

  Returns `{:error, :unparseable}` rather than raising: a non-JSON line on the
  harness's stdout is ordinary, not a defect. Any line with a `"type"` is
  `{:ok, event}`; the caller decides which types matter.
  """
  @spec parse_event(binary()) :: {:ok, map()} | {:error, :unparseable}
  def parse_event(line) when is_binary(line) do
    case Jason.decode(line) do
      {:ok, %{"type" => type} = event} when is_binary(type) -> {:ok, event}
      _ -> {:error, :unparseable}
    end
  end

  @doc """
  Whether an event is the authoritative terminal record (`type: "result"`).

  The `result` line is the one to meter from: `assistant` events carry a
  per-turn `message.usage`, and summing those double-counts against the
  totals the `result` line already reports.
  """
  @spec result_event?(map()) :: boolean()
  def result_event?(%{"type" => "result"}), do: true
  def result_event?(_event), do: false

  @doc """
  Whether an event is the harness's opening line (`type: "system"`,
  `subtype: "init"`).

  Shared by the funding, model-identity and version readers.
  """
  @spec init_event?(map()) :: boolean()
  def init_event?(%{"type" => "system", "subtype" => "init"}), do: true
  def init_event?(_event), do: false

  @doc """
  The tool invocations and outcomes carried by one harness event.

  Returns `[]` for events that carry none, which is most of them, and one fact
  per content block otherwise. A call appears in three envelopes:

    * `stream_event` / `content_block_start` announces it (id and name only,
      no `input` key, so merging with the completion cannot blank the input)
    * `assistant` carries the `tool_use` block with its input: `"invoked"`
    * `user` carries the `tool_result`: `"error"` when `is_error: true`,
      otherwise `"ok"`; it names only the `tool_use_id`, and the caller
      (`Lagrange.Engine.Roles.Model.ToolCalls`) correlates it to a name

  A `tool_use` in an `assistant` envelope right after a text block whose last
  line is a label (`tool_label/1`) carries it as `:label` (`agents/FR-308`).

  A call a sub-agent makes carries the spawning call's id as
  `:parent_tool_use_id`, from the envelope's non-empty
  `parent_tool_use_id`.

  Reads no `usage`: that is `extract_usage/1`'s, and summing per-turn usage
  double-counts. Unknown shapes yield `[]` rather than raising.
  """
  @spec tool_events(map()) :: [map()]
  def tool_events(%{"parent_tool_use_id" => parent} = event)
      when is_binary(parent) and parent != "" do
    event |> tool_facts() |> Enum.map(&Map.put(&1, :parent_tool_use_id, parent))
  end

  def tool_events(event), do: tool_facts(event)

  defp tool_facts(%{"type" => "assistant", "message" => %{"content" => content}})
       when is_list(content) do
    {facts, _previous} =
      Enum.flat_map_reduce(content, nil, fn block, previous ->
        {Enum.map(invoked(block), &labelled(&1, previous)), block}
      end)

    facts
  end

  defp tool_facts(%{"type" => "user", "message" => %{"content" => content}})
       when is_list(content) do
    Enum.flat_map(content, &resolved/1)
  end

  # The announcement. `input` is absent rather than `nil`, so merging it with
  # the completion under one `tool_use_id` cannot blank the input.
  defp tool_facts(%{
         "type" => "stream_event",
         "event" => %{
           "type" => "content_block_start",
           "content_block" => %{"type" => "tool_use", "id" => id, "name" => name}
         }
       })
       when is_binary(id) and id != "" and is_binary(name) and name != "" do
    [%{tool_use_id: id, name: name, status: "invoked"}]
  end

  defp tool_facts(_event), do: []

  # `TranscriptPayload` refuses a `:tool_call` row without both, so drop it here.
  defp invoked(%{"type" => "tool_use", "id" => id, "name" => name} = block)
       when is_binary(id) and id != "" and is_binary(name) and name != "" do
    [%{tool_use_id: id, name: name, status: "invoked", input: Map.get(block, "input")}]
  end

  defp invoked(_block), do: []

  defp labelled(fact, %{"type" => "text", "text" => text}) when is_binary(text) do
    line = text |> String.split("\n") |> List.last()

    case tool_label(line) do
      nil -> fact
      label -> Map.put(fact, :label, label)
    end
  end

  defp labelled(fact, _previous), do: fact

  @label_graphemes 60

  @doc """
  The label a line names for the tool call after it (`agents/FR-308`): `"» "`
  then non-blank text, trimmed and cut to #{@label_graphemes} graphemes. Any
  other line, a finished one included, is `nil`.
  """
  @spec tool_label(binary()) :: binary() | nil
  def tool_label(line) when is_binary(line) do
    with "» " <> rest <- line,
         label when label != "" <- String.trim(rest) do
      String.slice(label, 0, @label_graphemes)
    else
      _ -> nil
    end
  end

  # `result` is kept even when `nil` (`TranscriptPayload` requires the key), and
  # `denial` sits beside it so the raw text stays as the harness sent it.
  defp resolved(%{"type" => "tool_result", "tool_use_id" => id} = block)
       when is_binary(id) and id != "" do
    content = Map.get(block, "content")
    event = %{tool_use_id: id, status: outcome(block), result: content}

    case denial(content) do
      nil -> [event]
      detail -> [Map.put(event, :denial, detail)]
    end
  end

  defp resolved(_block), do: []

  defp outcome(%{"is_error" => true}), do: "error"
  defp outcome(_block), do: "ok"

  # Stands in for a `redacted_thinking` block's withheld text, so a reader can
  # tell withheld reasoning from none; the store refuses an empty
  # `:model_output`, so it must be a fixed, non-empty string.
  @redacted_thinking_marker "[reasoning withheld: the provider redacted this block]"

  @doc """
  The model's newly-produced output carried by one harness event, as
  `{block, text}` deltas.

  `block` is the harness's own content-block name: `"text"`, `"thinking"` or
  `"redacted_thinking"` (the closed set `blocks/0`). Most events carry none,
  and unknown shapes yield `[]`.

  The text is carried unmodified: `"text"` deltas concatenated in arrival
  order reconstruct the assistant message byte for byte, so a caller must not
  trim, join with a separator or re-encode them. That holds per block only;
  filter to `"text"` before concatenating, since reasoning interleaves.

  Only `stream_event` is read. The `assistant` envelope repeats the same bytes
  and is `tool_events/1`'s. `parent_tool_use_id` is always null here
  (forwarded sub-agent turns are `sub_agent_turns/1`'s), and no `usage` is
  read. Empty text yields `[]`.

  `signature_delta` and `input_json_delta` yield nothing here; the tool input
  arrives whole in the `assistant` message. A caller that wants
  `input_json_delta` reads it off the raw event for itself.
  """
  @spec block_deltas(map()) :: [{binary(), binary()}]
  def block_deltas(%{"type" => "stream_event", "event" => event}) when is_map(event),
    do: block_output(event)

  def block_deltas(_event), do: []

  defp block_output(%{
         "type" => "content_block_delta",
         "delta" => %{"type" => "text_delta", "text" => text}
       })
       when is_binary(text) and text != "",
       do: [{"text", text}]

  # The CLI currently ships every `thinking_delta` with `"thinking" => ""`, so
  # this does not match today; it is ready for a build that ships the text.
  # Liveness comes from `deliberating?/1`.
  defp block_output(%{
         "type" => "content_block_delta",
         "delta" => %{"type" => "thinking_delta", "thinking" => thinking}
       })
       when is_binary(thinking) and thinking != "",
       do: [{"thinking", thinking}]

  # Redacted reasoning is an opaque blob: yielded once as the marker, never stored.
  defp block_output(%{
         "type" => "content_block_start",
         "content_block" => %{"type" => "redacted_thinking"}
       }),
       do: [{"redacted_thinking", @redacted_thinking_marker}]

  # `content_block_start` for other block types, `content_block_stop`,
  # `message_start`, `message_delta`, `message_stop`, `signature_delta` and
  # `input_json_delta` all land here; none is a defect.
  defp block_output(_event), do: []

  @doc """
  The closed set of content-block names `block_deltas/1` can yield.

  Exported so `RunEvent`'s emit validation uses this list instead of a copy.
  """
  @spec blocks() :: [binary()]
  def blocks, do: ~w(text thinking redacted_thinking)

  @doc """
  Whether this event is the harness reporting that the model is deliberating.

  The `system`/`thinking_tokens` announcement, carrying `estimated_tokens` and
  `estimated_tokens_delta`. A liveness signal, since thinking text is not on
  the wire. A predicate only: a caller wants liveness, and the
  transcript takes the numbers through `harness_events/1`.
  """
  @spec deliberating?(map()) :: boolean()
  def deliberating?(%{"type" => "system", "subtype" => "thinking_tokens"}), do: true
  def deliberating?(_event), do: false

  # The harness lifecycle subtypes the transcript carries. `api_error` is
  # absent because `classify_result/1` already records that refusal.
  # `thinking_tokens` is high-rate; `Lagrange.Engine.Roles.Model.Harness`
  # throttles it.
  @harness_subtypes ~w(init api_retry compact_boundary thinking_tokens)

  @doc """
  The harness's own lifecycle announcements carried by one event, as
  `{:harness_event, subtype, fields}`.

  `subtype` is the harness's string, unmapped; `fields` is every other key
  verbatim, including ones this platform has never seen. An `api_retry`
  carries `attempt`, `maxRetries`, `delayMs` and `error`, which tell a reader
  whether a run is stuck or waiting.

  These are records only: nothing branches on them (a retry does not extend
  the deadline). Hook announcements are not carried, since they would leak
  host operator configuration into a tenant's transcript. Unknown shapes
  yield `[]`.
  """
  @spec harness_events(map()) :: [{:harness_event, binary(), map()}]
  def harness_events(%{"type" => "system", "subtype" => subtype} = event)
      when is_binary(subtype) do
    if subtype in @harness_subtypes do
      [{:harness_event, subtype, Map.drop(event, ["type", "subtype"])}]
    else
      []
    end
  end

  def harness_events(_event), do: []

  @doc """
  The closed set of harness lifecycle subtypes the transcript carries.
  """
  @spec harness_subtypes() :: [binary()]
  def harness_subtypes, do: @harness_subtypes

  # Both names the harness gives the delegating tool are live: the tool-use
  # block says `Agent` on current versions, while the session's opening tool
  # list still says `Task`.
  @spawning_tools ~w(Agent Task)

  @doc """
  The tool names that spawn a sub-agent.
  """
  @spec spawning_tools() :: [binary()]
  def spawning_tools, do: @spawning_tools

  @doc """
  The sub-agent turns carried by one event, as `{parent_tool_use_id, role,
  text}`, attributing a sub-agent's work to the call that spawned it.

  A forwarded turn arrives whole on an `assistant` or `user` envelope with a
  non-null `parent_tool_use_id`, so one message is one yield. It arrives only
  when the invocation passes `--forward-subagent-text`.

  Only text blocks are read (tool calls are `tool_events/1`'s). An empty turn
  yields nothing, since `TranscriptPayload` refuses an empty
  `:model_output`. Unknown shapes yield `[]`.
  """
  @spec sub_agent_turns(map()) :: [{binary(), binary(), binary()}]
  def sub_agent_turns(%{
        "type" => role,
        "parent_tool_use_id" => parent,
        "message" => %{"content" => content}
      })
      when role in ["assistant", "user"] and is_binary(parent) and parent != "" do
    case turn_text(content) do
      "" -> []
      text -> [{parent, role, text}]
    end
  end

  def sub_agent_turns(_event), do: []

  # `content` may be a bare string; the Anthropic message format allows it.
  defp turn_text(content) when is_binary(content), do: content

  defp turn_text(content) when is_list(content) do
    content
    |> Enum.filter(&match?(%{"type" => "text", "text" => text} when is_binary(text), &1))
    |> Enum.map_join("\n", & &1["text"])
  end

  defp turn_text(_content), do: ""

  @doc """
  Classifies a `result` event's terminal disposition, as
  `{cause, harness_account}`.

  The cause is this platform's, over a closed set; the second element is what
  the harness said, verbatim (`harness_account/1`).

  Neither `subtype` nor `is_error` is authoritative alone. A `--max-turns`
  cap reports `subtype: "error_max_turns", is_error: false`, and a provider
  refusal (e.g. an invalid API key) reports `subtype: "success", is_error:
  true` with the provider's error as the answer text. Both are read, and a
  refusal is detected from the `result` payload.

  The harness retries a refusal for about three minutes, longer than
  `no_output_deadline_ms/0`, so in practice the deadline usually records such
  a run as `:unresponsive` first; nothing here can check the credential
  before launch.

  `error_max_budget_usd`, the plan's `--max-budget-usd` reached
  (`model-access/FR-029`), is `{:capped, _}` too: a limit, not a crash.

  Any other subtype returns `{:failed, subtype}` rather than a new atom,
  keeping the outcome set closed.
  """
  @type terminal_cause ::
          {:ok, :success}
          | {:capped, String.t()}
          | {:failed, String.t()}
          | {:refused, Backend.Refusal.t()}

  @spec classify_result(map()) :: {terminal_cause(), map()}
  def classify_result(%{"type" => "result"} = event),
    do: {terminal_cause(event), harness_account(event)}

  defp terminal_cause(%{"subtype" => "success"} = event) do
    # A refusal arrives as `subtype: "success"`, so check for it first.
    case result_refusal(event) do
      {:refused, _refusal} = refused -> refused
      :not_a_refusal -> {:ok, :success}
    end
  end

  defp terminal_cause(%{"subtype" => "error_max_turns"}), do: {:capped, "error_max_turns"}

  defp terminal_cause(%{"subtype" => "error_max_budget_usd"}),
    do: {:capped, "error_max_budget_usd"}

  defp terminal_cause(%{"subtype" => subtype}) when is_binary(subtype), do: {:failed, subtype}

  defp terminal_cause(_event), do: {:failed, "missing_subtype"}

  @doc """
  What the harness itself said about how the run ended.

  Evidence, not a decision: nothing branches on it. It sits beside the
  platform's cause so a disagreement between them stays visible. Any
  `subtype` is carried verbatim. Cost and usage are `extract_usage/1`'s and
  are not read here.

  The five keys are always present; `nil` means the harness did not report it.
  """
  @spec harness_account(map()) :: map()
  def harness_account(event) when is_map(event) do
    %{
      "subtype" => Map.get(event, "subtype"),
      "permission_denials" => Map.get(event, "permission_denials"),
      "num_turns" => Map.get(event, "num_turns"),
      "duration_ms" => Map.get(event, "duration_ms"),
      "stop_reason" => Map.get(event, "stop_reason")
    }
  end

  # A refusal that reached the terminal event. The HTTP status is only in the
  # `result` text. Requires both `is_error` and a status: either alone would
  # misclassify ordinary failures or output that mentions a 429.
  defp result_refusal(%{"is_error" => true, "result" => result}) when is_binary(result) do
    case Regex.run(~r/API Error:\s*(\d{3})/, result) do
      [_match, status] ->
        case Backend.classify_status(String.to_integer(status)) do
          {:refused, refusal} ->
            {:refused,
             %{refusal | detail: "the provider refused: #{String.slice(result, 0, 300)}"}}

          :not_a_refusal ->
            :not_a_refusal
        end

      nil ->
        :not_a_refusal
    end
  end

  defp result_refusal(_event), do: :not_a_refusal

  @doc """
  Extracts the self-reported consumption from a `result` event.

  Always `measurement: :self_reported`: `total_cost_usd` is the harness's own
  estimate, not observed billing. Reads `usage` (`snake_case`), not
  `modelUsage` (`camelCase`).

  Returns `:unmeterable` when no usable usage is present, which is distinct
  from a measured zero.
  """
  @spec extract_usage(map()) :: Usage.extraction()
  def extract_usage(%{"type" => "result"} = event) do
    usage = Map.get(event, "usage")

    if is_map(usage) and Usage.present?(usage, harness_token_fields()) do
      {:ok, Usage.new(:self_reported, harness_counts(usage), Map.get(event, "total_cost_usd"))}
    else
      Usage.unmeterable()
    end
  end

  def extract_usage(_event), do: Usage.unmeterable()

  # `usage` keys match `Usage.token_fields/0` letter for letter.
  defp harness_token_fields do
    Enum.map(Usage.token_fields(), &Atom.to_string/1)
  end

  defp harness_counts(usage) do
    Map.new(Usage.token_fields(), fn field ->
      {field, Map.get(usage, Atom.to_string(field), 0)}
    end)
  end

  @doc """
  The idempotency key for one invocation: `session_id` plus the result `uuid`.

  `session_id` alone is stable across `--resume` while usage is
  per-invocation, so keying on it would under-count resumed runs.

  `key_origin` is `:preset` when the platform assigned the session id before
  launch, `:platform_synthesized` when it was recovered from the stream.
  """
  @spec idempotency_key(map(), keyword()) :: InvocationIdentity.reading()
  def idempotency_key(event, opts \\ [])

  def idempotency_key(%{"type" => "result"} = event, opts) do
    session_id = Map.get(event, "session_id")
    result_uuid = Map.get(event, "uuid")
    preset = Keyword.get(opts, :session_id)

    cond do
      is_nil(session_id) or is_nil(result_uuid) ->
        InvocationIdentity.unidentifiable()

      not is_nil(preset) and to_string(preset) == session_id ->
        {:ok, %{session_id: session_id, result_uuid: result_uuid, key_origin: :preset}}

      true ->
        {:ok,
         %{
           session_id: session_id,
           result_uuid: result_uuid,
           key_origin: :platform_synthesized
         }}
    end
  end

  def idempotency_key(_event, _opts), do: InvocationIdentity.unidentifiable()
end
