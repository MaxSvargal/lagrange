defmodule Lagrange.Loop.Stand.ScriptedAgent do
  @moduledoc """
  A coder that plays a script instead of a model: each turn takes the next
  step, writes its files into the worktree, reports its calls' usage as
  `stream-json` events (calling `on_call` per event with the call's
  context and key, as the CLI adapter does) and ends with its
  closing note. Every request is logged.

  A step is a map: `write:` (`%{path => content}`), `delete:` (paths),
  `calls:` (input tokens, `{input, tools}`, or a usage map with
  `input`, `cache_creation`, `cache_read` and `output` (or `outputs:`, one figure per
  block, as a call whose output grows), optionally with
  `tools:`; default `[1000]`), `blocks:`
  (events per call, one message id, as the CLI streams content blocks;
  default 1), `id:` (one message id for every call of the turn, as the
  agent CLI reuses one across the calls of a turn), `output:`
  (tokens per call, default 100), `note:` (a map, or `:none`),
  `soft_note:` (the note when the stable-point message reached the
  turn), `compact:` (a compaction event), `cost:`, `run:` (a function of
  the request, run before the files are written) and `replay:` (recorded
  `stream-json` events the turn reports instead of its own, each call's
  context passed to `on_call`; or a function of the request that returns
  them when the turn runs, for events that hold a time relative to it).
  `note: :malformed` closes with a note lacking its fields. A step with
  `refused:` (the limit text), `exit:` (a status) or `silent:` (minutes)
  fails the turn as the CLI adapter does: `{:error, {:limited, text}}`,
  `{:error, {:agent_exit, status, tail}}` or `{:error, {:agent_silent,
  minutes, tail}}`.

  `auth_status/1` answers the option `:auth` (default `:ok`), or, when it is
  a function, its answer for the option `:env`, the checked account's
  environment.
  """
  @moduledoc tier: :internal

  @behaviour Lagrange.Loop.Agent

  @note %{"done" => "did the task", "fragile" => "nothing", "next" => "the next task"}
  @malformed %{"summary" => "a closing note without its fields"}

  @doc "A script of `steps`; pass it as `agent_opts: [script: script]`."
  def start(steps) do
    tag = System.unique_integer([:positive])

    {:ok, pid} =
      Elixir.Agent.start_link(fn -> %{steps: steps, log: [], sessions: 0, tag: tag} end)

    pid
  end

  @doc "The requests the script received, in order."
  def requests(script), do: Elixir.Agent.get(script, &Enum.reverse(&1.log))

  @doc "The steps the script has not played."
  def left(script), do: Elixir.Agent.get(script, & &1.steps)

  @impl true
  def auth_status(opts) do
    case Keyword.get(opts, :auth, :ok) do
      answer when is_function(answer, 1) -> answer.(Keyword.get(opts, :env, []))
      answer -> answer
    end
  end

  @impl true
  def turn(request, opts) do
    script = Keyword.fetch!(opts, :script)

    {step, session} =
      Elixir.Agent.get_and_update(script, fn state ->
        {step, steps} =
          case state.steps do
            [step | rest] -> {step, rest}
            [] -> {%{}, []}
          end

        n = if request.resume, do: state.sessions, else: state.sessions + 1
        session = request.resume || "session-#{state.tag}-#{n}"
        {{step, session}, %{state | steps: steps, sessions: n}}
      end)

    if fun = step[:run], do: fun.(request)

    case failed(step) do
      nil ->
        play(request, script, step, session)

      error ->
        log(script, request, session, false, true)
        error
    end
  end

  defp failed(%{refused: text}), do: {:error, {:limited, text}}
  defp failed(%{exit: status}), do: {:error, {:agent_exit, status, "[]"}}
  defp failed(%{silent: minutes}), do: {:error, {:agent_silent, minutes, "[]"}}
  defp failed(_step), do: nil

  defp log(script, request, session, soft, halted) do
    Elixir.Agent.update(script, fn state ->
      %{
        state
        | log: [Map.merge(request, %{session: session, soft: soft, halted: halted}) | state.log]
      }
    end)
  end

  defp play(request, script, step, session) do
    step =
      case step[:replay] do
        replay when is_function(replay, 1) -> %{step | replay: replay.(request)}
        _ -> step
      end

    read_only? =
      is_binary(request[:tools]) and not String.contains?(request[:tools], ["Edit", "Write"])

    denials =
      if read_only?,
        do:
          for(
            {path, _} <- Map.get(step, :write, %{}),
            do: %{"tool_name" => "Write", "tool_input" => %{"file_path" => path}}
          ),
        else: []

    for {path, content} <- Map.get(step, :write, %{}), not read_only? do
      file = Path.join(request.cwd, path)
      File.mkdir_p!(Path.dirname(file))
      File.write!(file, content)
    end

    for path <- Map.get(step, :delete, []), do: File.rm(Path.join(request.cwd, path))

    edits? = Map.get(step, :write, %{}) != %{}

    calls =
      case step[:replay] do
        nil -> Map.get(step, :calls, [1000])
        recorded -> Enum.map(Lagrange.Loop.Agent.Stream.calls(recorded), & &1.context)
      end

    last = length(calls) - 1

    {events, halted, soft} =
      calls
      |> Enum.with_index()
      |> Enum.reduce_while({[], false, false}, fn {call, i}, {events, _halted, soft} ->
        default_tools = if edits? and i == last, do: ["Edit"], else: ["Read"]

        {usage, tools} =
          case call do
            {%{} = usage, tools} -> {usage, tools}
            %{} = usage -> {usage, Map.get(usage, :tools, default_tools)}
            {context, tools} -> {%{input: context}, tools}
            context -> {%{input: context}, default_tools}
          end

        context =
          Map.get(usage, :input, 0) + Map.get(usage, :cache_creation, 0) +
            Map.get(usage, :cache_read, 0)

        id = step[:id] || "msg-#{session}-#{System.unique_integer([:positive])}"
        blocks = Map.get(step, :blocks, 1)

        uses =
          Enum.map(
            tools,
            &%{
              "type" => "tool_use",
              "id" => "tu-#{System.unique_integer([:positive])}",
              "name" => &1
            }
          )

        soft = soft or soft_seen?(request)

        # One event per content block, as the CLI streams them; the last block holds the tool uses.
        Enum.reduce_while(1..blocks, {:cont, {events, false, soft}}, fn block, {_, acc} ->
          {events, _halted, soft} = acc

          event = %{
            "type" => "assistant",
            "session_id" => session,
            "message" => %{
              "id" => id,
              "usage" => %{
                "input_tokens" => Map.get(usage, :input, 0),
                "cache_creation_input_tokens" => Map.get(usage, :cache_creation, 0),
                "cache_read_input_tokens" => Map.get(usage, :cache_read, 0),
                "output_tokens" =>
                  case Map.get(usage, :outputs) do
                    nil -> Map.get(usage, :output, Map.get(step, :output, 100))
                    outputs -> Enum.at(outputs, block - 1)
                  end
              },
              "content" =>
                if(block == blocks, do: uses, else: [%{"type" => "text", "text" => "block"}])
            }
          }

          {_key, call} = Lagrange.Loop.Agent.Stream.call(event)

          case request.on_call.(context, call) do
            :halt -> {:halt, {:halt, {[event | events], true, soft}}}
            :cont -> {:cont, {:cont, {[event | events], false, soft or soft_seen?(request)}}}
          end
        end)
      end)

    events =
      if step[:compact],
        do: [%{"type" => "system", "subtype" => "compact_boundary"} | events],
        else: events

    note =
      cond do
        soft and Map.has_key?(step, :soft_note) -> step.soft_note
        Map.get(step, :note) == :none -> nil
        Map.get(step, :note) == :malformed -> @malformed
        true -> Map.get(step, :note, @note)
      end

    result = %{
      "type" => "result",
      "session_id" => session,
      "result" => "turn done",
      "structured_output" => note,
      "total_cost_usd" => Map.get(step, :cost, 0.01),
      "permission_denials" => denials
    }

    events =
      cond do
        step[:replay] -> step.replay
        halted -> Enum.reverse(events)
        true -> Enum.reverse([result | events])
      end

    log(script, request, session, soft, halted)

    {:ok,
     %{
       session_id: session,
       text: "turn done",
       note: if(halted, do: nil, else: note),
       events: events,
       wall_ms: 5,
       halted: halted
     }}
  end

  defp soft_seen?(request) do
    case List.keyfind(request.env, "LAGRANGE_LOOP_SOFT", 0) do
      {_, file} -> File.exists?(file)
      nil -> false
    end
  end
end
