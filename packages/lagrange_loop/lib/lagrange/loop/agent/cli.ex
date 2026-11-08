defmodule Lagrange.Loop.Agent.Cli do
  @moduledoc """
  The coder through the agent CLI on the loop's machine (`coding-loop/FR-007`):
  `claude -p --output-format stream-json` in the worktree with the
  product's project settings (`--setting-sources project`), the loop's
  settings layer beside them (`--settings`), one fixed system prompt per
  role, the closing note's schema (`--json-schema`), and
  `GATEHOUSE_ACTOR=agent` and `GATEHOUSE_LOOP` in its environment. The
  prompt goes on stdin. Option `:executable` names the CLI (default `claude`).
  """
  @moduledoc tier: :internal

  @behaviour Lagrange.Loop.Agent

  @not_signed_in "agent CLI not signed in: export CLAUDE_CODE_OAUTH_TOKEN (claude setup-token)"

  alias Lagrange.Loop.Agent.Stream

  @impl true
  def turn(request, opts \\ []) do
    executable = Keyword.get(opts, :executable, "claude")
    session = request.resume || uuid()

    prompt_file =
      Path.join(System.tmp_dir!(), "loop-prompt-#{System.unique_integer([:positive])}")

    File.write!(prompt_file, request.prompt)
    started = System.monotonic_time(:millisecond)

    try do
      port =
        Port.open({:spawn_executable, System.find_executable("sh")}, [
          :binary,
          :exit_status,
          {:line, 4_194_304},
          {:cd, request.cwd},
          {:env, env(request, prompt_file)},
          {:args,
           [
             "-c",
             ~s(exec "$0" "$@" < "$LAGRANGE_LOOP_PROMPT"),
             executable | args(request, session)
           ]}
        ])

      {events, status, halted} = collect(port, request.on_call, [], "", false)
      result = Stream.result(events) || %{}

      turn = %{
        session_id: Stream.session_id(events) || session,
        text: result["result"] || "",
        note: result["structured_output"],
        events: events,
        wall_ms: System.monotonic_time(:millisecond) - started,
        halted: halted
      }

      cond do
        Stream.not_signed_in?(events) -> {:error, @not_signed_in}
        halted or result != %{} -> {:ok, turn}
        true -> {:error, {:agent_exit, status, tail(events)}}
      end
    after
      File.rm(prompt_file)
    end
  end

  @doc "The harness fault a turn returns when the agent CLI is not signed in."
  @spec not_signed_in() :: String.t()
  def not_signed_in, do: @not_signed_in

  @doc "The argv of one turn, the prompt aside: the same for every session of a role but for the session flag."
  @spec args(Lagrange.Loop.Agent.request(), String.t()) :: [String.t()]
  def args(request, session) do
    model = request.model

    ["-p", "--output-format", "stream-json", "--verbose", "--setting-sources", "project"] ++
      ["--permission-mode", "bypassPermissions"] ++
      ["--append-system-prompt", request.system, "--settings", request.settings] ++
      ["--json-schema", JSON.encode!(request.schema), "--model", model[:model]] ++
      optional("--effort", model[:effort]) ++
      optional("--max-turns", model[:max_turns]) ++
      optional("--max-budget-usd", model[:max_budget_usd]) ++
      optional("--tools", Map.get(request, :tools)) ++
      if(request.resume, do: ["--resume", session], else: ["--session-id", session])
  end

  defp optional(_flag, nil), do: []
  defp optional(flag, value), do: [flag, to_string(value)]

  defp env(request, prompt_file) do
    [
      {~c"LAGRANGE_LOOP_PROMPT", String.to_charlist(prompt_file)},
      {~c"GATEHOUSE_ACTOR", ~c"agent"},
      {~c"GATEHOUSE_LOOP", ~c"1"},
      {~c"CLAUDECODE", false}
    ] ++ Enum.map(request.env, fn {k, v} -> {String.to_charlist(k), value(v)} end)
  end

  defp value(false), do: false
  defp value(v), do: String.to_charlist(v)

  defp collect(port, on_call, events, partial, halted) do
    receive do
      {^port, {:data, {:noeol, chunk}}} ->
        collect(port, on_call, events, partial <> chunk, halted)

      {^port, {:data, {:eol, chunk}}} ->
        case decode(partial <> chunk) do
          nil ->
            collect(port, on_call, events, "", halted)

          event ->
            events = [event | events]

            with context when is_integer(context) <- Stream.call_context(event),
                 :halt <- on_call.(context) do
              stop(port)
              {Enum.reverse(events), :halted, true}
            else
              _ -> collect(port, on_call, events, "", halted)
            end
        end

      {^port, {:exit_status, status}} ->
        {Enum.reverse(events), status, halted}
    end
  end

  defp stop(port) do
    case Port.info(port, :os_pid) do
      {:os_pid, pid} -> System.cmd("kill", ["-TERM", to_string(pid)], stderr_to_stdout: true)
      nil -> :ok
    end

    Port.close(port)
  catch
    :error, _ -> :ok
  end

  defp decode(line) do
    case JSON.decode(line) do
      {:ok, %{} = event} -> event
      _ -> nil
    end
  end

  defp tail(events), do: events |> Enum.take(-3) |> inspect(limit: 20, printable_limit: 400)

  defp uuid do
    <<a::32, b::16, _::4, c::12, _::2, d::62>> = :crypto.strong_rand_bytes(16)

    <<a::32, b::16, 4::4, c::12, 2::2, d::62>>
    |> Base.encode16(case: :lower)
    |> then(fn hex ->
      Enum.join(
        [
          binary_part(hex, 0, 8),
          binary_part(hex, 8, 4),
          binary_part(hex, 12, 4),
          binary_part(hex, 16, 4),
          binary_part(hex, 20, 12)
        ],
        "-"
      )
    end)
  end
end
