defmodule Lagrange.Loop.Probe do
  @moduledoc """
  The probe session that tells whether the agent CLI accepts sessions again
  after a usage limit refusal (`coding-loop/FR-013`): one turn with no tools
  on the fallback model through `Lagrange.Loop.Accounts`, so an account held
  for a limit starts no probe and a refused probe holds its account as a
  refused coder turn does. The watch retries the runs a refusal parked only
  once a probe is accepted (`Lagrange.Loop.Settle`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Accounts, AgentSeat, Prompt}
  alias Lagrange.Loop.Agent.{Cli, Stream}

  @prompt "Answer with the single word ok."
  @schema %{"type" => "object", "properties" => %{"ok" => %{"type" => "boolean"}}}

  @doc """
  Whether one probe session in `cwd` under the loop settings `config` ended
  with an answer and no limit refusal. Options: `:agent` (default the agent
  CLI), `:agent_opts`, `:pool` (default the default account of `config`) and
  `:seats`, the host's seat store, which seats sessions again once the probe
  is accepted (`coding-loop/FR-1954`).
  """
  @spec accepted?(Path.t(), keyword(), keyword()) :: boolean()
  def accepted?(cwd, config, opts \\ []) do
    agent = Keyword.get(opts, :agent, Cli)
    agent_opts = Keyword.get(opts, :agent_opts, [])
    entry = get_in(config, [:models, :fallback, :contained]) || [model: "sonnet"]
    model = Keyword.put(entry, :max_turns, 1)

    request = %{
      prompt: @prompt,
      system: "",
      settings: Prompt.settings(),
      cwd: cwd,
      model: model,
      resume: nil,
      schema: @schema,
      tools: nil,
      env: [],
      on_call: fn _context, _call -> :cont end
    }

    result =
      Accounts.turn(request, &agent.turn(&1, agent_opts),
        pool: Keyword.get_lazy(opts, :pool, fn -> Accounts.pool(nil, config) end),
        machine: nil,
        waiting: fn -> :ok end,
        limit_wait: config[:limit_wait],
        session_resumes: 0,
        kind: "probe",
        notify: fn _ -> :ok end
      )

    accepted? =
      match?({:ok, %{events: events}} when is_list(events), result) and
        Stream.limit(elem(result, 1).events) == nil

    if accepted?, do: AgentSeat.accept(opts[:seats])
    accepted?
  end
end
