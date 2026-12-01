defmodule Lagrange.Engine.Harness.Fake do
  @moduledoc """
  An in-memory `Lagrange.Engine.Harness` for `:dev` and `:test` (`engine/FR-441`):
  an invocation answers a fixed turn of `Lagrange.Engine.Harness.Event` structs,
  starts no process and reads no credential. A role given a script
  (`script/2`, `engine/FR-446`) answers its replies in order instead and
  raises on a turn past them; a function script answers every turn from
  its prompt. Each prompt is logged for `calls/1` (`Lagrange.Fake`).
  """
  @behaviour Lagrange.Engine.Harness
  @behaviour Lagrange.Fake

  alias Lagrange.Engine.Harness.Event
  alias Lagrange.Engine.Harness.Spec

  @ceilings %{variant: %{"render" => 6}, run: %{"render" => 12}, capture: %{"compare" => 3}}

  @doc "A valid spec to start."
  @spec spec() :: Spec.t()
  def spec do
    %Spec{
      role: :coder,
      prompt: "say hello",
      storage_path: System.tmp_dir!(),
      attribution: %{tenant_id: nil, run_id: nil}
    }
  end

  @typedoc "A reply, or a function of the prompt that returns one."
  @type reply :: String.t() | map() | (String.t() | [map()] -> String.t() | map())

  @doc """
  Scripts `role`'s replies for the calling process and the processes it
  starts (`Lagrange.Engine.Binding.lookup/1`): a list answers in order, a
  function answers every turn. A map reply answers as its JSON.
  """
  @impl Lagrange.Fake
  @spec script(atom(), [reply()] | (String.t() | [map()] -> String.t() | map())) :: :ok
  def script(role, replies)
      when is_atom(role) and (is_list(replies) or is_function(replies, 1)) do
    {:ok, agent} = Agent.start_link(fn -> {replies, 0} end)
    Process.put({__MODULE__, :script, role}, agent)
    log()
    :ok
  end

  @doc "Clears the calling process's scripts and prompt log."
  @impl Lagrange.Fake
  @spec reset() :: :ok
  def reset do
    for {{__MODULE__, _kind, _role} = key, _agent} <- Process.get(), do: Process.delete(key)
    Process.delete({__MODULE__, :log})
    :ok
  end

  @doc "The prompts `role` was sent under the calling test, in order."
  @impl Lagrange.Fake
  @spec calls(atom()) :: [String.t() | [map()]]
  def calls(role) do
    case Lagrange.Engine.Binding.lookup({__MODULE__, :log}) do
      nil -> []
      log -> for {^role, prompt} <- Agent.get(log, &Enum.reverse/1), do: prompt
    end
  end

  defp log do
    case Process.get({__MODULE__, :log}) do
      nil ->
        {:ok, log} = Agent.start_link(fn -> [] end)
        Process.put({__MODULE__, :log}, log)
        log

      log ->
        log
    end
  end

  defp record(role, prompt) do
    case Lagrange.Engine.Binding.lookup({__MODULE__, :log}) do
      nil -> :ok
      log -> Agent.update(log, &[{role, prompt} | &1])
    end
  end

  @doc "The harness lines one invocation answers with, as the harness writes them."
  @spec lines(Spec.t()) :: [map()]
  def lines(%Spec{role: role, prompt: prompt}) do
    reply = answer(role, prompt)
    text = text(reply)

    [
      %{"type" => "system", "subtype" => "init", "session_id" => "fake", "model" => "fake"},
      %{
        "type" => "assistant",
        "message" => %{"content" => [%{"type" => "text", "text" => text}]}
      },
      %{
        "type" => "result",
        "subtype" => "success",
        "is_error" => false,
        "result" => text,
        "session_id" => "fake"
      }
      |> structured(reply)
    ]
  end

  defp answer(role, prompt) do
    record(role, prompt)

    case Lagrange.Engine.Binding.lookup({__MODULE__, :script, role}) do
      nil -> reply(prompt)
      agent -> next(agent, role, prompt)
    end
  end

  defp next(agent, role, prompt) do
    case Agent.get_and_update(agent, &pop/1) do
      {:ok, reply} when is_function(reply, 1) ->
        reply.(prompt)

      {:ok, reply} ->
        reply

      {:spent, turn} ->
        raise ArgumentError, "no scripted reply left for #{inspect(role)} (turn #{turn})"
    end
  end

  defp pop({fun, turns}) when is_function(fun, 1), do: {{:ok, fun}, {fun, turns + 1}}
  defp pop({[reply | rest], turns}), do: {{:ok, reply}, {rest, turns + 1}}
  defp pop({[], turns}), do: {{:spent, turns + 1}, {[], turns + 1}}

  defp text(reply) when is_binary(reply), do: reply
  defp text(reply) when is_map(reply), do: Jason.encode!(reply)

  defp structured(result, reply) when is_map(reply),
    do: Map.put(result, "structured_output", reply)

  defp structured(result, _reply), do: result

  defp reply(prompt) when is_binary(prompt), do: "fake reply to: " <> prompt
  defp reply(_blocks), do: "fake reply"

  @impl true
  def start(%Spec{} = spec), do: {:ok, Enum.map(lines(spec), &event/1)}

  @impl true
  def driver, do: __MODULE__

  @impl true
  def offline_driver, do: __MODULE__

  @impl true
  def invoke_metered(nil, _prompt, _invocation, _opts, _attribution), do: {:refused, :no_driver}

  def invoke_metered(_driver, prompt, _invocation, opts, _attribution) do
    role = opts |> Keyword.get(:raw_record, %{}) |> Map.get(:role)
    events = Enum.map(lines(%Spec{spec() | role: role, prompt: prompt}), &event/1)
    {:ok, %{text: List.last(events).raw["result"], events: events}}
  end

  @impl true
  def put_stage(opts, stage) do
    stage
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Enum.reduce(opts, fn {key, value}, acc -> Keyword.put_new(acc, key, value) end)
  end

  @impl true
  def confine_egress(_opts), do: :unavailable

  @impl true
  def escalation_ms, do: 0

  @impl true
  def interrupt(_pid), do: :ok

  @impl true
  def flush_interrupts, do: :ok

  @impl true
  def tenant_funded?(_tenant_ref), do: false

  @impl true
  def command, do: "fake"

  @impl true
  def commands, do: ["fake"]

  @impl true
  def version, do: "0.0.0"

  @impl true
  def version_floor, do: "0.0.0"

  @impl true
  def meets_version_floor?, do: true

  @impl true
  def reported_version(%{"claude_code_version" => version}) when is_binary(version), do: version
  def reported_version(_init), do: :unknown

  @impl true
  def executable_evidence,
    do: %{path: "fake", digest: :unavailable, size: :unavailable, host_version: "0.0.0"}

  @impl true
  def grant_ceilings(scope), do: Map.fetch!(@ceilings, scope)

  @impl true
  def grants_held, do: []

  @impl true
  def grant(_scope), do: nil

  @impl true
  def allow(_token, _names, _profiles), do: :ok

  @impl true
  def allows?(%{allow: names}, tool) when is_list(names), do: tool in names
  def allows?(_grant, _tool), do: true

  @impl true
  def revoke(_token), do: :ok

  @impl true
  def revoke_run(_run_id), do: :ok

  @impl true
  def lookup(_token), do: :error

  @impl true
  def spend(_token, _tool), do: :ok

  @impl true
  def decode(line) when is_binary(line) do
    case Jason.decode(line) do
      {:ok, %{"type" => type} = map} when is_binary(type) -> {:ok, map}
      _other -> {:error, :unparseable}
    end
  end

  @impl true
  def event(%Event{} = event), do: event

  def event(raw) when is_map(raw) do
    subtype = if is_binary(raw["subtype"]), do: raw["subtype"]
    %Event{kind: kind(raw), subtype: subtype, raw: raw}
  end

  @impl true
  def fold(lines) do
    Enum.flat_map(lines, fn line ->
      case decode(line) do
        {:ok, raw} -> [event(raw)]
        {:error, :unparseable} -> []
      end
    end)
  end

  @impl true
  def result_line?(raw), do: match?(%{"type" => "result"}, raw)

  @impl true
  def classify_result(%{"type" => "result"} = raw),
    do: {{:ok, :success}, Map.take(raw, ["subtype", "is_error"])}

  @impl true
  def lifecycle(_raw), do: []

  @impl true
  def block_deltas(_raw), do: []

  @impl true
  def blocks, do: ~w(text thinking redacted_thinking)

  @impl true
  def tool_label(_line), do: nil

  @impl true
  def tool_events(_raw), do: []

  @impl true
  def spawning_tools, do: []

  @impl true
  def sub_agent_turns(_raw), do: []

  defp kind(%{"type" => "system", "subtype" => "init"}), do: :init
  defp kind(%{"type" => "system"}), do: :system
  defp kind(%{"type" => "result"}), do: :result
  defp kind(%{"type" => "assistant"}), do: :assistant
  defp kind(%{"type" => "user"}), do: :user
  defp kind(_raw), do: :other
end
