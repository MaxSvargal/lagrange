defmodule Lagrange.Loop.Steward do
  @moduledoc """
  The loop host's steward (`coding-loop/FR-365`): each pass reads the
  policy file (`Lagrange.Loop.Steward.Policy`) and the repository's rows of
  the verdict stream, and for each row an entry's trigger matches checks the
  action's own preconditions in the runner, not in a prompt, before it
  calls the verb (`Lagrange.Loop.Steward.Actions`). A policy that does not
  read allows nothing and is escalated.

  Preconditions: a land needs a green `prepush` row naming the batch's
  branches; a converge, a read-only check whose changed roles the entry's
  `roles` all list; a deploy, a green `prepush` row of a commit; a rerun, a
  red, lost or classified row; an answer, an `ask` row and the entry's fixed
  `answer` or a model choice among its `options`; an approval, a row naming
  a change. What fails one is escalated to the digest
  (`Lagrange.Loop.Steward.Digest`) and not acted on.

  Before those, the author check (`coding-loop/FR-366`,
  `Lagrange.Loop.Steward.Authorship`): a land, approval or deploy of work
  the steward wrote, a commit marked `Acted-By: steward` or a branch a
  session it started made, is escalated for the orchestrator or person.

  Every action gets a start row and a result row from the runner
  (`Lagrange.Loop.Steward.Audit`). An action that ran is not taken again on
  the same row; one that failed is retried on the next pass. The state file
  (default: the stream's path with `.steward`) holds the rows acted on and
  the tries.

  Options: `:root`, `:repo` (default the root's basename), `:stream`,
  `:policy`, `:log`, `:state`, `:now` and `:actions` (default
  `Lagrange.Loop.Steward.HostActions`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Verdicts, VerdictReact}
  alias Lagrange.Loop.Steward.{Audit, Authorship, Digest, HostActions, Policy}

  @type result :: {String.t(), String.t() | {:error, term()} | {:escalated, String.t()}}

  @doc "One pass for the repository at `opts[:root]`; each action taken, failed or escalated."
  @spec pass(keyword()) :: [result()]
  def pass(opts) do
    ctx = context(opts)

    case Policy.read(ctx.policy_path) do
      {:error, reason} ->
        escalate(ctx, %{
          key: "policy:#{ctx.policy_path}:#{:erlang.phash2(reason)}",
          kind: "policy",
          text: "the policy #{ctx.policy_path} allows nothing: #{reason}"
        })

        [{"policy", {:error, reason}}]

      {:ok, policy} ->
        rows = Verdicts.read(ctx.stream)
        ctx = Map.merge(ctx, %{policy: policy, rows: rows})

        candidates =
          for trigger <- triggers(ctx, rows),
              entry <- Policy.matching(policy, ctx.repo, trigger),
              do: {entry, trigger}

        {_state, results} =
          Enum.reduce(candidates, {state(ctx.state_path), []}, fn candidate, acc ->
            consider(candidate, acc, ctx)
          end)

        Enum.reverse(results)
    end
  end

  defp context(opts) do
    root = Keyword.fetch!(opts, :root)
    stream = opts[:stream] || Verdicts.path()

    %{
      root: root,
      repo: opts[:repo] || Path.basename(root),
      stream: stream,
      state_path: opts[:state] || stream <> ".steward",
      policy_path: opts[:policy] || Policy.path(),
      log: Audit.path(opts),
      now: opts[:now] || DateTime.utc_now(),
      actions: opts[:actions] || HostActions,
      opts: opts
    }
  end

  # The repository's rows the steward may act on: never its own.
  defp triggers(ctx, rows),
    do: Enum.filter(rows, &(&1["row"] != "steward" and &1["repo"] == ctx.repo))

  defp consider({entry, trigger}, {state, results}, ctx) do
    key = entry.id <> "|" <> trigger["id"]

    if Map.has_key?(state["done"], key) do
      {state, results}
    else
      case own_work(entry, trigger, state, ctx) || check(entry, trigger, ctx) do
        {:ok, call} -> act(entry, trigger, key, call, state, results, ctx)
        {:escalate, kind, text} -> escalated(key, kind, text, trigger, state, results, ctx)
      end
    end
  end

  # FR-366: never land, approve or deploy what the steward wrote; checked
  # before the action's own preconditions, so no verb of it runs.
  defp own_work(entry, trigger, state, ctx) do
    case Authorship.own_work(entry.action, trigger, ctx.root, state["started"]) do
      nil ->
        nil

      why ->
        {:escalate, "own work",
         "the steward will not #{entry.action} its own work (#{why}); " <>
           "the orchestrator or person decides #{trigger["id"]}"}
    end
  end

  # The runner's checks before any verb runs; the verb as a function of the
  # action's context when they hold.
  defp check(%{action: :land}, trigger, ctx) do
    cond do
      not green_prepush?(trigger) ->
        {:escalate, "precondition", "land needs a green prepush row; #{trigger["id"]} is not one"}

      Authorship.branches(trigger) == [] ->
        {:escalate, "precondition", "the green row #{trigger["id"]} names no branches to land"}

      true ->
        {:ok, &ctx.actions.land(trigger, &1)}
    end
  end

  defp check(%{action: :converge} = entry, trigger, ctx) do
    listed = List.wrap(entry.limits[:roles])

    case ctx.actions.converge_check(trigger, action_ctx(ctx, entry)) do
      {:ok, %{roles: roles} = check} ->
        case roles -- listed do
          [] ->
            {:ok, &ctx.actions.converge(trigger, &1)}

          outside ->
            {:escalate, "outside the policy",
             "a converge of #{check[:host]} would change #{Enum.join(outside, ", ")}, " <>
               "which entry #{entry.id} does not list (it lists #{Enum.join(listed, ", ")}): " <>
               "#{check[:diff]}"}
        end

      {:error, reason} ->
        {:escalate, "precondition", "the converge check failed: #{inspect_reason(reason)}"}
    end
  end

  defp check(%{action: :deploy}, trigger, ctx) do
    if green_prepush?(trigger) and is_binary(trigger["commit"]),
      do: {:ok, &ctx.actions.deploy(trigger, &1)},
      else:
        {:escalate, "precondition",
         "a staging deploy needs a green prepush row of a commit; #{trigger["id"]} is not one"}
  end

  defp check(%{action: :rerun}, trigger, ctx) do
    if trigger["row"] == "classified" or trigger["status"] in ["red", "lost"],
      do: {:ok, &ctx.actions.rerun(trigger, &1)},
      else: {:escalate, "precondition", "a rerun needs a red, lost or classified row"}
  end

  defp check(%{action: :answer} = entry, trigger, ctx) do
    cond do
      trigger["row"] != "ask" or not is_binary(trigger["run"]) ->
        {:escalate, "precondition", "an answer needs an ask row of a run"}

      is_binary(text = entry.limits[:answer]) ->
        {:ok, &ctx.actions.answer(trigger, text, &1)}

      (options = List.wrap(entry.limits[:options])) != [] ->
        {:ok, &choose_and_answer(ctx, trigger, options, &1)}

      true ->
        {:escalate, "precondition", "entry #{entry.id} lists no answer and no options"}
    end
  end

  defp check(%{action: :approve}, trigger, ctx) do
    if is_binary(trigger["change"]),
      do: {:ok, &ctx.actions.approve(trigger, &1)},
      else: {:escalate, "precondition", "an approval needs a row naming a change"}
  end

  # D2: the model's answer must be one of the options the policy lists.
  defp choose_and_answer(ctx, trigger, options, actx) do
    case ctx.actions.choose(trigger, options, actx) do
      {:ok, pick, usage} ->
        if pick in options do
          with {:ok, done} <- ctx.actions.answer(trigger, pick, actx),
               do: {:ok, Map.update(done, :usage, usage, &add_usage(&1, usage))}
        else
          {:escalate, "outside the policy",
           "the model chose #{inspect(pick)}, which is none of #{Enum.join(options, ", ")}"}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp act(entry, trigger, key, call, state, results, ctx) do
    attempt = get_in(state, ["tries", key, "count"]) || 0
    fields = %{what: "on #{trigger["id"]}", evidence: "trigger row #{trigger["id"]}"}
    Audit.row(ctx, "start", entry, trigger, Map.put(fields, :attempt, attempt + 1))

    result = run(call, action_ctx(ctx, entry))

    case result do
      {:ok, done} ->
        Audit.row(ctx, "result", entry, trigger, %{
          what: "ok: #{done.result}",
          evidence: done.command,
          attempt: attempt + 1
        })

        state =
          state
          |> put_in(["done", key], done.result)
          |> Map.update!("started", &Enum.uniq(&1 ++ List.wrap(done[:started])))

        save!(ctx, state)
        {state, [{key, done.result} | results]}

      {:escalate, kind, text} ->
        Audit.row(ctx, "result", entry, trigger, %{
          what: "escalated: #{text}",
          evidence: "trigger row #{trigger["id"]}",
          attempt: attempt + 1
        })

        escalated(key, kind, text, trigger, state, results, ctx)

      {:error, reason} ->
        Audit.row(ctx, "result", entry, trigger, %{
          what: "failed: #{inspect_reason(reason)}",
          evidence: "trigger row #{trigger["id"]}",
          attempt: attempt + 1
        })

        state = put_in(state, ["tries", key], %{"count" => attempt + 1})
        save!(ctx, state)
        {state, [{key, {:error, reason}} | results]}
    end
  end

  defp run(call, actx) do
    call.(actx)
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp escalated(key, kind, text, trigger, state, results, ctx) do
    escalate(ctx, %{key: key, kind: kind, text: text, trigger: trigger["id"]})
    state = put_in(state, ["done", key], "escalated")
    save!(ctx, state)
    {state, [{key, {:escalated, text}} | results]}
  end

  defp escalate(ctx, entry), do: Digest.add(ctx.root, ctx.now, entry)

  defp action_ctx(ctx, entry), do: %{root: ctx.root, repo: ctx.repo, entry: entry, opts: ctx.opts}

  defp green_prepush?(row),
    do: row["row"] == "verdict" and row["gate"] == "prepush" and row["status"] in ["green", "ok"]

  defp add_usage(a, b),
    do: %{
      turns: (a[:turns] || 0) + (b[:turns] || 0),
      tokens: (a[:tokens] || 0) + (b[:tokens] || 0)
    }

  defp inspect_reason(reason) when is_binary(reason), do: reason
  defp inspect_reason(reason), do: inspect(reason)

  @doc """
  The steward's state at `path`: `done` (row key to what was done), `tries`
  and `started` (the branches its sessions made).
  """
  @spec state(Path.t()) :: map()
  def state(path) do
    blank = %{"done" => %{}, "tries" => %{}, "started" => []}

    with {:ok, text} <- File.read(path),
         {:ok, %{} = s} <- JSON.decode(text) do
      Map.merge(blank, s)
    else
      _ -> blank
    end
  end

  defp save!(ctx, state), do: VerdictReact.save!(ctx.state_path, state)
end
