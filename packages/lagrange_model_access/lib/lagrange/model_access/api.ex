defmodule Lagrange.ModelAccess.Api do
  @moduledoc """
  The `:api` backend kind (`model-access/FR-050`): a tool loop the platform
  runs over a model provider's Messages API, behind the same
  `Lagrange.ModelAccess.Cli.Driver` contract the delegated CLI meets.

  It writes the harness's event shapes (an init line, an `assistant` line per
  model call, a `user` line per round of tool results, a terminal `result`
  line), so readers and the engine see one stream whichever kind ran. Each
  `assistant` line carries the call's measured usage, which
  `Lagrange.ModelAccess.Consumption.record_api/3` meters call by call.

  Each request marks the system prompt and its last message for the provider's
  prompt cache (`model-access/FR-060`). The marks are the request's alone: the
  history and the session file do not carry them.

  Configured by `config :lagrange_model_access, Lagrange.ModelAccess.Api`:

    * `:api_key` -- the platform's key; a launch's `:api_key` (an
      organization's own) wins;
    * `:provider` -- an `Lagrange.ModelAccess.Api.Provider`, by default
      `Lagrange.ModelAccess.Api.Provider.Anthropic`. A launch's
      `:api_provider` wins: a binding to the OpenAI-compatible adapter runs on
      its module and its own key, never the platform's (`model-access/FR-065`);
    * `:req_options` -- passed to the provider.

  `Lagrange.ModelAccess.Cli.interrupt/1` interrupts it as it does the CLI.
  """
  @moduledoc tier: :public

  @behaviour Lagrange.ModelAccess.Cli.Driver

  alias Lagrange.Engine.Prompt.Boundary
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.ModelAccess.Api.Provider.OpenAICompatible
  alias Lagrange.ModelAccess.Api.Tools
  alias Lagrange.ModelAccess.Backend
  alias Lagrange.ModelAccess.Catalog
  alias Lagrange.ModelAccess.Cli
  alias Lagrange.ModelAccess.Cli.Egress
  alias Lagrange.ModelAccess.Cli.Interruption
  alias Lagrange.ModelAccess.Credentials
  alias Lagrange.Storage.Backend, as: Files

  @interrupt {Cli, :interrupt}
  @default_model "claude-sonnet-5-5"
  @max_tokens 32_000

  @doc """
  Runs one interaction as a tool loop over the provider's Messages API.

  ## Options

    * `:api_key` -- the credential this launch runs on.
    * `:model`, `:effort`, `:max_turns`, `:max_budget_usd`, `:system`,
      `:tools`, `:disallowed_tools`, `:session_id`, `:resume_session_id` --
      as the delegated CLI reads them.
    * `:thinking` -- `:off` leaves thinking out of each call.
    * `:fast` -- `true` asks each call for fast output (`"speed": "fast"`)
      when `Catalog.fast?/2` holds, and prices it at the fast rates
      (`model-access/FR-077`).
    * `:tool_grant` -- a grant token: its platform tools are offered and its
      egress confinement applies to every tool command.
    * `:mcp_servers` -- `{name, route}` of each declared server: its tools are
      offered as `mcp__<name>__<tool>` and called through its route
      (`model-access/FR-073`).
    * `:on_event` -- as `Lagrange.ModelAccess.Cli.invoke/3`.
  """
  @impl true
  def invoke(prompt, %{storage_path: storage_path} = paths, opts) do
    {provider, opts} = Keyword.pop_lazy(opts, :api_provider, &provider/0)

    case key(provider, opts) do
      nil ->
        {:error, :unauthenticated}

      key ->
        Cli.exclusively(storage_path, fn ->
          :ok = Files.mkdir_p(storage_path)
          loop(prompt, paths, {provider, key}, opts)
        end)
    end
  end

  @doc "Whether a launch begun now has a key to run on."
  @impl true
  def availability do
    if key([]),
      do: Backend.available(:api),
      else:
        Backend.unavailable(
          :api,
          :unauthenticated,
          "no API key: set ANTHROPIC_API_KEY, or the organization supplies its own"
        )
  end

  @pre_launch_refusals [:unauthenticated, :agent_home_busy, :unsupported_prompt_shape]

  @doc "Whether `reason` was produced before any model call was paid for."
  @impl true
  def pre_launch_refusal?(reason) when reason in @pre_launch_refusals, do: true
  def pre_launch_refusal?({tag, _detail}) when tag in @pre_launch_refusals, do: true
  def pre_launch_refusal?(_reason), do: false

  defp key(opts), do: present(Keyword.get(opts, :api_key)) || present(config()[:api_key])

  defp key(OpenAICompatible, _opts), do: Credentials.get("OPENAI_COMPATIBLE_API_KEY") || ""
  defp key(_provider, opts), do: key(opts)

  defp present(value) when is_binary(value) and value != "", do: value
  defp present(_none), do: nil

  defp config, do: Lagrange.ModelAccess.Config.of(__MODULE__)

  defp provider, do: Keyword.get(config(), :provider, Lagrange.ModelAccess.Api.Provider.Anthropic)

  defp loop(prompt, paths, {provider, key}, opts) do
    token = Keyword.get(opts, :tool_grant)
    tools = Tools.definitions(opts, token)
    system = system(opts)
    model = Keyword.get(opts, :model) || @default_model
    {session_id, history} = session(paths.storage_path, opts)

    state = %{
      provider: provider,
      key: key,
      model: Catalog.provider_id(model, :anthropic) || model,
      opts: opts,
      tools: tools,
      token: token,
      system: system,
      place: place(paths, token || Keyword.get(opts, :mcp_servers, []) != []),
      storage_path: paths.storage_path,
      session_id: session_id,
      messages: history ++ user_messages(prompt),
      events: [],
      turns: 0,
      text: "",
      stop_reason: nil,
      usage: %{input: 0, output: 0, cache_read: 0, cache_creation: 0},
      cost: Decimal.new(0),
      started: System.monotonic_time(:millisecond),
      on_event: Keyword.get(opts, :on_event),
      halt: nil
    }

    # ⚠️ Held until the provider first answers: a key it refuses leaves no line.
    init = %{
      "type" => "system",
      "subtype" => "init",
      "apiKeySource" => key_source(provider),
      "model" => state.model,
      "session_id" => session_id,
      "tools" => Tools.names(tools),
      "lagrange_backend" => "api",
      "lagrange_provider" => provider_name(provider),
      "prompt_version" => prompt_version(system)
    }

    state
    |> Map.put(:held, [init])
    |> turn()
  after
    Cli.flush_interrupts()
  end

  defp key_source(OpenAICompatible), do: "OPENAI_COMPATIBLE_API_KEY"
  defp key_source(_provider), do: "ANTHROPIC_API_KEY"

  defp provider_name(OpenAICompatible), do: "openai_compatible"
  defp provider_name(_provider), do: "anthropic"

  defp turn(%{halt: reason} = state) when not is_nil(reason),
    do: finish(state, "error_during_execution", {:halted, reason})

  defp turn(state) do
    body = request(state)
    ref = make_ref()
    parent = self()

    on_event = fn
      {:text, text} -> send(parent, {:api_delta, ref, text})
      _other -> :ok
    end

    call =
      background(fn ->
        state.provider.messages(body,
          key: state.key,
          on_event: on_event,
          req_options: Keyword.get(config(), :req_options, [])
        )
      end)

    case await(call, ref, state) do
      {:done, {:ok, reply}, state} ->
        state |> replied(reply) |> after_reply(reply)

      {:done, {:error, reason, reply}, state} ->
        failed(state, reason, reply)

      {:done, {:crash, reason}, state} ->
        finish(state, "error_during_execution", {:provider_crashed, reason})

      {:stopped, reason, state} ->
        state
        |> emit(%{"type" => "system", "subtype" => "api_call_abandoned", "model" => state.model})
        |> finish("error_during_execution", reason)
    end
  end

  defp failed(%{turns: 0} = state, reason, %{id: nil}) do
    if state.provider.unauthenticated?(reason),
      do: {:error, {:unauthenticated, reason}},
      else: finish(state, "error_during_execution", {:provider, reason})
  end

  defp failed(state, reason, reply) do
    state = if reply.id, do: replied(state, reply), else: state
    finish(state, "error_during_execution", {:provider, reason})
  end

  defp after_reply(state, %{tool_calls: []}), do: finish(state, "success", nil)

  defp after_reply(state, reply) do
    cond do
      state.halt ->
        finish(state, "error_during_execution", {:halted, state.halt})

      max_turns?(state) ->
        finish(state, "error_max_turns", nil)

      over_budget?(state) ->
        finish(state, "error_max_budget_usd", nil)

      true ->
        run_tools(state, reply.tool_calls)
    end
  end

  defp max_turns?(state) do
    case Keyword.get(state.opts, :max_turns) do
      max when is_integer(max) -> state.turns >= max
      _unbounded -> false
    end
  end

  defp over_budget?(state) do
    case Keyword.get(state.opts, :max_budget_usd) do
      nil -> false
      budget -> Decimal.compare(state.cost, Decimal.new(to_string(budget))) != :lt
    end
  end

  defp run_tools(state, calls) do
    place = state.place
    token = state.token
    servers = Keyword.get(state.opts, :mcp_servers, [])
    ref = make_ref()

    call =
      background(fn ->
        Enum.map(calls, fn tool ->
          {content, error?} = Tools.call(tool.name, tool.input, place, token, servers)

          %{
            "type" => "tool_result",
            "tool_use_id" => tool.id,
            "content" => content,
            "is_error" => error?
          }
        end)
      end)

    case await(call, ref, state) do
      {:done, {:ok, results}, state} ->
        message = %{"role" => "user", "content" => results}
        line = %{message | "content" => Enum.map(results, &Tools.as_text/1)}

        state
        |> emit(%{"type" => "user", "session_id" => state.session_id, "message" => line})
        |> Map.update!(:messages, &(&1 ++ [message]))
        |> save()
        |> turn()

      {:done, {:crash, reason}, state} ->
        finish(state, "error_during_execution", {:tool_crashed, reason})

      {:stopped, reason, state} ->
        finish(state, "error_during_execution", reason)
    end
  end

  # ⚠️ The work runs in a linked process that always exits normally, so a crash
  # there is a result here and this process's death still ends it.
  defp background(fun) do
    parent = self()
    tag = make_ref()
    carried = Lagrange.Owner.carry()

    pid =
      spawn_link(fn ->
        Lagrange.Owner.adopt(carried)

        result =
          try do
            {:ok, fun.()}
          catch
            kind, reason -> {:crash, {kind, reason}}
          end

        send(parent, {tag, unwrap(result)})
      end)

    {pid, tag}
  end

  defp unwrap({:ok, {:ok, _reply} = ok}), do: ok
  defp unwrap({:ok, {:error, _reason, _reply} = error}), do: error
  defp unwrap({:ok, results}) when is_list(results), do: {:ok, results}
  defp unwrap({:crash, _reason} = crash), do: crash

  defp await({pid, tag} = call, ref, state) do
    receive do
      {^tag, result} ->
        {:done, result, drain(ref, state)}

      {:api_delta, ^ref, text} ->
        state =
          emit(state, %{
            "type" => "stream_event",
            "session_id" => state.session_id,
            "event" => %{
              "type" => "content_block_delta",
              "delta" => %{"type" => "text_delta", "text" => text}
            }
          })

        if state.halt,
          do: {:stopped, {:halted, state.halt}, stop(pid, state)},
          else: await(call, ref, state)

      @interrupt ->
        {:stopped, :interrupted, stop(pid, state)}
    end
  end

  defp drain(ref, state) do
    receive do
      {:api_delta, ^ref, _text} -> drain(ref, state)
    after
      0 -> state
    end
  end

  defp stop(pid, state) do
    Process.unlink(pid)
    Process.exit(pid, :kill)
    state
  end

  defp replied(state, reply) do
    usage = Map.merge(%{cache_read_input_tokens: 0, cache_creation_input_tokens: 0}, reply.usage)
    {priced, price} = Catalog.price(reply.model || state.model, usage, fast: fast?(state))
    content = reply.content

    state
    |> emit(%{
      "type" => "assistant",
      "session_id" => state.session_id,
      "uuid" => uuid(),
      "message" =>
        %{
          "id" => reply.id,
          "role" => "assistant",
          "model" => reply.model || state.model,
          "content" => content,
          "stop_reason" => reply.stop_reason,
          "usage" => %{
            "input_tokens" => usage.input_tokens,
            "output_tokens" => usage.output_tokens,
            "cache_read_input_tokens" => usage.cache_read_input_tokens,
            "cache_creation_input_tokens" => usage.cache_creation_input_tokens
          },
          "cost_usd" => Decimal.to_float(price)
        }
        |> estimated(priced, price)
    })
    |> Map.merge(%{
      turns: state.turns + 1,
      text: reply.text,
      stop_reason: reply.stop_reason,
      messages: state.messages ++ [%{"role" => "assistant", "content" => content}],
      cost: Decimal.add(state.cost, price),
      usage: %{
        input: state.usage.input + usage.input_tokens,
        output: state.usage.output + usage.output_tokens,
        cache_read: state.usage.cache_read + usage.cache_read_input_tokens,
        cache_creation: state.usage.cache_creation + usage.cache_creation_input_tokens
      }
    })
    |> save()
  end

  # `model-access/FR-070`: a price taken at the catalog's highest is a ceiling.
  defp estimated(message, :estimated, price) do
    :ok = Catalog.told_estimate(%{model: message["model"], price: price})
    Map.put(message, "cost_estimated", true)
  end

  defp estimated(message, :ok, _price), do: message

  defp finish(state, subtype, failure) do
    usage = state.usage

    state =
      emit(state, %{
        "type" => "result",
        "subtype" => subtype,
        "is_error" => subtype != "success",
        "result" => state.text,
        "session_id" => state.session_id,
        "uuid" => uuid(),
        "num_turns" => state.turns,
        "duration_ms" => System.monotonic_time(:millisecond) - state.started,
        "stop_reason" => state.stop_reason,
        "usage" => %{
          "input_tokens" => usage.input - usage.cache_read - usage.cache_creation,
          "output_tokens" => usage.output,
          "cache_read_input_tokens" => usage.cache_read,
          "cache_creation_input_tokens" => usage.cache_creation
        },
        "total_cost_usd" => Decimal.to_float(state.cost)
      })

    events = Enum.reverse(state.events)

    case failure do
      nil -> {:ok, %{text: state.text, events: events}}
      reason -> {:error, %Interruption{reason: reason, events: events}}
    end
  end

  defp emit(%{held: [_ | _] = held} = state, raw),
    do: Enum.reduce(held ++ [raw], %{state | held: []}, &emit(&2, &1))

  defp emit(state, raw) do
    event = Wire.event(raw)
    state = %{state | events: [event | state.events]}

    case state.on_event && state.on_event.(event) do
      {:halt, reason} -> %{state | halt: state.halt || reason}
      _continue -> state
    end
  end

  defp request(state) do
    %{
      "model" => state.model,
      "max_tokens" => Keyword.get(state.opts, :max_tokens, @max_tokens),
      "system" => [cached(%{"type" => "text", "text" => state.system})],
      "messages" => List.update_at(state.messages, -1, &cached_message/1)
    }
    |> put_unless_empty("tools", state.tools)
    |> put_thinking(Keyword.get(state.opts, :thinking))
    |> put_effort(Keyword.get(state.opts, :effort))
    |> put_speed(fast?(state))
  end

  defp fast?(state),
    do: Keyword.get(state.opts, :fast) == true and Catalog.fast?(state.model, :anthropic)

  defp put_speed(body, true), do: Map.put(body, "speed", "fast")
  defp put_speed(body, false), do: body

  defp cached(block), do: Map.put(block, "cache_control", %{"type" => "ephemeral"})

  defp cached_message(%{"content" => text} = message) when is_binary(text),
    do: %{message | "content" => [cached(%{"type" => "text", "text" => text})]}

  defp cached_message(%{"content" => [_ | _] = blocks} = message),
    do: %{message | "content" => List.update_at(blocks, -1, &cached/1)}

  defp cached_message(message), do: message

  defp put_unless_empty(body, _key, []), do: body
  defp put_unless_empty(body, key, value), do: Map.put(body, key, value)

  defp put_thinking(body, :off), do: body
  defp put_thinking(body, _on), do: Map.put(body, "thinking", %{"type" => "adaptive"})

  defp put_effort(body, nil), do: body

  defp put_effort(body, effort),
    do: Map.put(body, "output_config", %{"effort" => to_string(effort)})

  defp system(opts) do
    opts
    |> Keyword.get(:system)
    |> List.wrap()
    |> Kernel.++([Boundary.statement()])
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.join("\n\n")
  end

  @doc """
  The version a system prompt is recorded under: a digest of its text, so two
  runs on the same instructions share it and an edit is a new version.
  """
  @spec prompt_version(String.t()) :: String.t()
  def prompt_version(system),
    do:
      "sha256:" <> String.slice(Base.encode16(:crypto.hash(:sha256, system), case: :lower), 0, 16)

  defp user_messages(prompt) when is_binary(prompt),
    do: [%{"role" => "user", "content" => prompt}]

  defp user_messages(messages) when is_list(messages), do: messages

  defp place(paths, token) do
    confined = if token, do: Egress.confine([]), else: []

    %{
      storage_path: paths.storage_path,
      cwd: Map.get(paths, :cwd),
      egress: Keyword.get(confined, :egress),
      env: Keyword.get(confined, :env, [])
    }
  end

  defp session(storage_path, opts) do
    case Keyword.get(opts, :resume_session_id) do
      nil ->
        {to_string(Keyword.get(opts, :session_id) || uuid()), []}

      resumed ->
        resumed = to_string(resumed)

        case Files.read(session_file(storage_path, resumed)) do
          {:ok, json} -> {resumed, Jason.decode!(json)}
          {:error, _missing} -> {resumed, []}
        end
    end
  end

  defp save(state) do
    path = session_file(state.storage_path, state.session_id)
    :ok = Files.mkdir_p(Path.dirname(path))
    :ok = Files.write(path, Jason.encode!(state.messages))
    state
  end

  defp session_file(storage_path, session_id),
    do: Path.join([storage_path, ".api-sessions", Path.basename(session_id) <> ".json"])

  defp uuid, do: Ecto.UUID.generate()
end
