defmodule Gatehouse.OpenSpec.Approve do
  @moduledoc """
  Approves changes by name (`verification/FR-1008`). Each named change that
  validates strictly and passes the status check is set to `approved`
  through `Gatehouse.OpenSpec.Metadata`, and its proposed contract, when
  `openspec: [proposed_contract:]` names one, becomes its `contract.yaml`.
  A change that fails is named with the reason and left as it was; the
  rest are approved. With `commit: true` the run is one commit whose
  trailers name who approved, under which rule, and the person
  (`verification/FR-9172`). What HEAD lacks of the changes goes into a
  commit before it, made without hooks: the gate runs once, on the approval.
  A refused commit leaves the files, the index and HEAD as they were and
  every change `refused`.

  `by:` says who approves: `:person` (by name), `:orchestrator`, which
  leaves to the person what `Gatehouse.OpenSpec.Escalation` names, or
  `{:rule, rule}` for
  the runner landing a plan under a person's written rule
  (`coding-loop/FR-027`), which also takes `person:`, the person whose
  approval the plan carries. An `:agent` actor is always refused, and a
  `:runner` actor only approves by a rule.

  `approve(root, names, opts)` takes `by:` (`:person`), `actor:`
  (`Gatehouse.Actor.current/0`), `commit:` (`false`), `person:` and
  `trailers:`, a list of `{key, value}` appended to the commit's trailers,
  `reapprove:` (`false`): with `true` an `approved` or `in-progress` change is
  approved on the same conditions as a draft and keeps its status, so an amended
  proposed contract becomes its `contract.yaml` (`verification/FR-1103`); an
  approved change is refused without it, and with nothing in its proposed
  folder, except by a rule (`verification/FR-1116`);
  a contract test written late moves alone when the contract names it
  (`verification/FR-1117`),
  a change whose delta modifies or removes a requirement of
  `openspec/guards.txt` is refused for `:orchestrator` and, approved by a
  person, records them as `guards:` in its `.openspec.yaml`, listed in the
  result's `guards:` map (`verification/FR-1188`),
  `narrow:` (`false`): with `true` a proposed contract that narrows the
  approved one is approved when an accepted SCR of the change covers each
  narrowed element, and covered `contract/` files the proposed directory
  lacks are removed (`verification/FR-1213`); only a person's run may
  narrow, or an orchestrator's where `openspec: [orchestrator_narrows:]` is
  set and `Gatehouse.OpenSpec.Approve.Narrowing` leaves the change to it,
  else `approve.narrow_actor`; each change is judged alone, and one refused
  refuses the others with `approve.narrow_together`,
  and `check:` (`false`): with `true` it decides the same way for any
  actor, makes the commit with its hooks on a throwaway clone alone
  (`Gatehouse.Clone.with_checkout/2`), and writes nothing here, so
  `approved:` names what would be approved. It returns
  `{:ok, %{approved:, refused:, fixes:, commit:}}`,
  `fixes:` holding the `Gatehouse.Refusal` keys of each refused
  change in order (`verification/FR-1102`), one per gap: the metric, contract,
  proposed contract and forward review checks are all named in one refusal
  (`verification/FR-12275`), `ready:` the `Gatehouse.OpenSpec.Ready`
  findings of each approved change (`verification/FR-1178`), `unbacked:` a line for each of
  their unbacked `depends_on` edges (`verification/FR-1294`), or `{:error, reason}` when
  the actor may not approve this way; nothing is written then.

  `Gatehouse.OpenSpec.Approve.Plan` decides what each approval moves: the
  files under `openspec: [proposed_contract_dir:]` move beside
  `contract.yaml` (`verification/FR-1211`), a proposed file no setting moves
  is refused (`verification/FR-1210`), and a change that already holds a
  `contract.yaml` is amended only when the comparator
  `openspec: [contract_comparator:]` names judges the proposed contract
  additive (`verification/FR-1212`); such a commit carries
  `Approval-Kind: amendment` or `narrowing` and one `Amends:` per change.
  `openspec: [reapprove_statuses:]` lists the statuses `reapprove:` amends
  in place (default `["in-progress"]`). Its callers
  are `mix gatehouse.openspec.approve` and the coding loop's plan approval.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{
    Approve.Narrowing,
    Approve.Plan,
    DependencyMet,
    ForwardReview,
    DeriveContract,
    Escalation,
    Guards,
    Metadata,
    MetricLine,
    ProposedContract,
    Ready,
    Status,
    Tasks,
    Tier,
    Tree,
    Validity
  }

  @type by :: :person | :orchestrator | {:rule, String.t()}
  @type result :: %{
          approved: [String.t()],
          refused: [{String.t(), String.t()}],
          fixes: [String.t()],
          ready: [Ready.finding()],
          unbacked: [String.t()],
          guards: %{optional(String.t()) => [String.t()]},
          commit: String.t() | nil
        }

  @doc "Approves the changes `names` in `root`; the module documentation lists the options."
  @spec approve(Path.t(), [String.t()], keyword()) :: {:ok, result()} | {:error, String.t()}
  def approve(root, names, opts \\ []) do
    by = Keyword.get(opts, :by, :person)
    actor = Keyword.get_lazy(opts, :actor, &Gatehouse.Actor.current/0)

    check? = Keyword.get(opts, :check, false)
    reapprove? = Keyword.get(opts, :reapprove, false)
    narrow? = Keyword.get(opts, :narrow, false)
    names = Enum.uniq(names)
    commit? = Keyword.get(opts, :commit, false) and not check?

    with :ok <- narrow_actor(root, narrow? && by, if(check?, do: :person, else: actor), names),
         :ok <- if(check?, do: allowed(:person, by), else: allowed(actor, by)),
         {:ok, person} <- if(check?, do: {:ok, nil}, else: person(root, by, opts[:person])),
         :ok <- commit_text(opts, person, root) do
      settings = Gatehouse.OpenSpec.settings(root)
      tree = Tree.load(root, settings)
      changes = Map.new(tree.changes, &{&1.id, &1})
      rows = Map.new(Status.rows(tree, settings), &{&1.id, &1})

      dirs = for name <- names, change = changes[name], do: change.dir
      how = {by, reapprove?, check?, narrow?}

      undoing(root, dirs, commit?, fn undo ->
        {approved, refused} =
          names
          |> Enum.map(&{&1, refusal(root, settings, how, changes[&1], rows[&1], &1)})
          |> Enum.split_with(fn {_name, decided} -> match?({:plan, _}, decided) end)

        plans = for {name, {:plan, plan}} <- approved, into: %{}, do: {name, plan}
        approved = for {name, _} <- approved, do: changes[name]

        guards =
          for c <- approved,
              ids = Guards.touched(root, c),
              ids != [],
              into: %{},
              do: {c.id, ids}

        write = fn ->
          Enum.flat_map(
            approved,
            &write(root, settings, &1, {plans[&1.id], guards[&1.id] || []})
          )
        end

        trailers = amends(approved, plans) ++ Keyword.get(opts, :trailers, [])

        outcome =
          cond do
            approved == [] -> {:ok, nil}
            narrow? and refused != [] -> with(_ <- undo.(), do: :together)
            check? -> rehearse(root, approved, opts)
            commit? -> commit(root, approved, trailers(by, person, trailers), write, undo)
            true -> with(_ <- write.(), do: {:ok, nil})
          end

        {approved, refused, commit} = settle(outcome, approved, refused)

        {:ok,
         %{
           approved: Enum.map(approved, & &1.id),
           refused:
             for(
               {name, gaps} <- refused,
               do: {name, gaps |> List.wrap() |> Enum.map_join("; ", &elem(&1, 1))}
             ),
           fixes: for({_name, gaps} <- refused, {key, _why} <- List.wrap(gaps), do: key),
           ready: Enum.flat_map(approved, &Ready.change(root, &1.id)),
           unbacked: unbacked(tree, settings, approved),
           guards: Map.take(guards, Enum.map(approved, & &1.id)),
           commit: commit
         }}
      end)
    end
  end

  defp settle({:ok, commit}, approved, refused), do: {approved, refused, commit}

  # verification/FR-1213: narrowings named together are signed together or not at all.
  defp settle(:together, approved, [{first, _} | _] = refused) do
    others = for c <- approved, do: {c.id, {"approve.narrow_together", "refused with #{first}"}}
    {[], others ++ refused, nil}
  end

  defp settle({:error, why}, [first | rest], refused) do
    others = for c <- rest, do: {c.id, {"approve.commit_refused", "refused with #{first.id}"}}
    {[], [{first.id, {"approve.commit_refused", why}} | others] ++ refused, nil}
  end

  # verification/FR-9172: the same approval, with its commit and its hooks, on a clone.
  defp rehearse(root, approved, opts) do
    opts =
      opts
      |> Keyword.merge(check: false, commit: true, actor: :person)
      |> Keyword.put_new_lazy(:person, fn -> Gatehouse.Person.git(root) end)

    rehearsed =
      Gatehouse.Clone.with_checkout(
        root,
        &approve(&1, Enum.map(approved, fn c -> c.id end), opts)
      )

    case rehearsed do
      {:ok, %{refused: []}} -> {:ok, nil}
      {:ok, %{refused: [{_id, why} | _]}} -> {:error, why}
      {:error, why} -> {:error, why}
    end
  end

  # Calls `fun` with a function that puts `dirs`, the index and HEAD back as they are now;
  # an exception calls it too.
  defp undoing(_root, _dirs, false, fun), do: fun.(fn -> :ok end)

  defp undoing(root, dirs, true, fun) do
    Gatehouse.TempPath.with_path("gatehouse-approve", fn kept ->
      head = git!(root, ["rev-parse", "HEAD"]) |> String.trim()
      index = git!(root, ["rev-parse", "--path-format=absolute", "--git-path", "index"])
      saved = [{String.trim(index), "index"} | for(d <- dirs, do: {Path.join(root, d), d})]
      for {from, to} <- saved, do: put_back(from, Path.join(kept, to))

      undo = fn ->
        for {to, from} <- saved, do: put_back(Path.join(kept, from), to)
        git!(root, ["update-ref", "-m", "approve: refused", "HEAD", head])
        :ok
      end

      try do
        fun.(undo)
      rescue
        error ->
          undo.()
          reraise error, __STACKTRACE__
      end
    end)
  end

  defp put_back(from, to) do
    File.rm_rf!(to)
    File.mkdir_p!(Path.dirname(to))
    {_, 0} = Gatehouse.Clone.copy(from, to)
  end

  # verification/FR-1212: an approval that changes an approved contract names its kind and each change.
  defp amends(approved, plans) do
    case for(c <- approved, plans[c.id].kind != :first, do: {c.id, plans[c.id].kind}) do
      [] ->
        []

      amended ->
        kind =
          if Enum.any?(amended, &(elem(&1, 1) == :narrowing)), do: :narrowing, else: :amendment

        [{"Approval-Kind", to_string(kind)} | for({id, _} <- amended, do: {"Amends", id})]
    end
  end

  # verification/FR-1213: who may narrow is a main session; else each named change is refused.
  defp narrow_actor(_root, false, _actor, _names), do: :ok

  defp narrow_actor(root, by, actor, names) do
    why =
      cond do
        by == :orchestrator and is_nil(Gatehouse.OpenSpec.settings(root)[:orchestrator_narrows]) ->
          "--narrow is a person's decision, not :orchestrator's, while " <>
            "`openspec: [orchestrator_narrows:]` is not set"

        by not in [:person, :orchestrator] ->
          "--narrow is a person's decision, not #{inspect(by)}'s"

        actor in [:agent, :runner] ->
          "--narrow is a person's decision; GATEHOUSE_ACTOR is #{actor}"

        true ->
          nil
      end

    if why,
      do:
        {:ok,
         %{
           approved: [],
           refused: for(name <- names, do: {name, why}),
           fixes: for(_ <- names, do: "approve.narrow_actor"),
           ready: [],
           unbacked: [],
           guards: %{},
           commit: nil
         }},
      else: :ok
  end

  # verification/FR-1294: the unbacked edges of each approved change, as lines.
  defp unbacked(tree, settings, approved) do
    ids = MapSet.new(approved, & &1.id)

    for edge <- DependencyMet.unbacked(tree, settings),
        edge.change.id in ids,
        do: Status.unbacked_message(edge)
  end

  defp allowed(:agent, _by),
    do: {:error, "GATEHOUSE_ACTOR is agent: an agent session never approves a change"}

  defp allowed(:runner, {:rule, _rule}), do: :ok

  defp allowed(:runner, _by),
    do: {:error, "GATEHOUSE_ACTOR is runner: the runner approves only by a person's written rule"}

  defp allowed(_actor, by) when by in [:person, :orchestrator], do: :ok
  defp allowed(_actor, {:rule, rule}) when is_binary(rule) and rule != "", do: :ok

  defp allowed(_actor, by),
    do: {:error, "#{inspect(by)} is not :person, :orchestrator or {:rule, rule}"}

  # `verification/FR-1426`: the person and each extra trailer go into the commit message, so
  # Cyrillic in them is refused before a file is written.
  defp commit_text(opts, person, root) do
    rows = [{"Person", person} | Keyword.get(opts, :trailers, [])]

    bad =
      for {key, value} <- rows,
          is_binary(value),
          match?({:error, _}, Gatehouse.MessageCheck.text("#{key}: #{value}", root)),
          do: key

    cond do
      not Keyword.get(opts, :commit, false) or bad == [] ->
        :ok

      true ->
        {:error,
         "the commit message would hold Cyrillic in #{Enum.join(bad, ", ")} (line 1 of the trailer); " <>
           "commit messages are English: write the text in English and mark a translation \"(translated)\""}
    end
  end

  defp person(_root, {:rule, rule}, nil),
    do:
      {:error,
       "approving by the rule #{rule} names the person whose approval it carries (person:)"}

  defp person(_root, _by, person) when is_binary(person), do: {:ok, person}

  # The same person a ceiling raise names (`verification/FR-1277`).
  defp person(root, _by, nil), do: {:ok, Gatehouse.Person.git(root)}

  defp refusal(_root, _settings, _by, nil, _row, name),
    do: {"approve.no_change", "no open change named #{name}"}

  defp refusal(root, settings, {by, reapprove?, check?, narrow?}, change, row, _name) do
    status = Metadata.text(change.metadata, "status")
    approved? = status == "approved" and not match?({:rule, _}, by)

    cond do
      row.verdict not in [:ok, :draft_with_work] ->
        {"approve.status_check", "status check: " <> Status.reason(row, settings)}

      approved? and not Plan.waiting?(root, settings, change) ->
        {"approve.nothing_waits", "is already approved and nothing waits in its proposed folder"}

      (approved? or status in settings[:reapprove_statuses]) and not reapprove? ->
        {"approve.in_progress", "is #{status}; only a draft is approved"}

      status not in ["draft", "approved"] and status not in settings[:reapprove_statuses] ->
        {"approve.not_draft", "is #{status}; only a draft is approved"}

      true ->
        case Validity.change(root, change.id, settings[:validate]) do
          :ok ->
            with [] <- gaps(root, settings, change, check?),
                 nil <-
                   if(status != "draft" and reapprove?, do: Plan.late(root, settings, change)),
                 {:plan, plan} <- Plan.decide(root, settings, change, narrow?),
                 nil <- escalation(root, settings, by, change, plan) do
              {:plan, plan}
            end

          {:error, reason} ->
            {"approve.invalid", "openspec validate --strict: " <> reason}
        end
    end
  end

  # verification/FR-1380: a draft refused for its metric keeps its files, so no contract is derived in it.
  defp gaps(root, settings, change, check?) do
    metric = metric_refusal(settings, change)

    Enum.reject(
      [
        metric,
        contract_refusal(root, settings, change, check? or metric != nil) ||
          proposed_refusal(root, settings, change),
        forward_refusal(root, change)
      ],
      &is_nil/1
    )
  end

  # Every gap at once: a design repaired heading by heading costs an approval run per heading.
  defp forward_refusal(root, change) do
    case ForwardReview.findings(root, change: change.id) do
      [] -> nil
      findings -> {"approve.forward_review", Enum.map_join(findings, "; ", & &1.message)}
    end
  end

  defp metric_refusal(settings, change) do
    case MetricLine.problem(change, settings) do
      nil -> nil
      message -> {"approve.no_metric", message}
    end
  end

  defp contract_refusal(root, settings, change, check?) do
    proposed = settings[:proposed_contract]

    if proposed && Metadata.text(change.metadata, "skip_specs") != "true" &&
         Tasks.parse(change.tasks) != [] &&
         not File.regular?(Path.join([root, change.dir, proposed])) &&
         not File.regular?(Path.join([root, change.dir, "contract.yaml"])) do
      derive(root, change, Path.join(change.dir, proposed), check?)
    end
  end

  defp derive(root, change, path, check?) do
    case DeriveContract.derive(root, change) do
      {:ok, yaml} ->
        unless check?, do: write_derived(root, path, yaml)
        nil

      {:unplaced, yaml, ids} ->
        unless check?, do: write_derived(root, path, yaml)

        {"approve.no_contract",
         "no task's Verify line places #{Enum.join(ids, ", ")}: write the rest of #{path} " <>
           "(verification/FR-1395)"}

      :none ->
        {"approve.no_contract",
         "has tasks and no #{path}: write it with status draft, " <>
           "level, version, requires, resources and the scenarios with id, test and app (verification/FR-1187)"}
    end
  end

  defp write_derived(root, path, yaml) do
    File.mkdir_p!(Path.dirname(Path.join(root, path)))
    File.write!(Path.join(root, path), yaml)
    IO.puts("derived #{path}:\n#{yaml}")
  end

  defp proposed_refusal(root, settings, change) do
    case ProposedContract.change_findings(root, settings, change) do
      [] ->
        nil

      findings ->
        {"approve.proposed_contract",
         "proposed contract: " <> Enum.map_join(findings, "; ", & &1.message)}
    end
  end

  defp escalation(root, settings, :orchestrator, change, plan) do
    reasons = Escalation.reasons(root, settings, change) ++ guard_reasons(root, change)

    {key, reasons} =
      if plan.kind == :narrowing,
        do: {"approve.narrow_actor", reasons ++ Narrowing.kept(root, settings, change, plan)},
        else: {"approve.escalation", reasons}

    if reasons != [],
      do: {key, "the person's to decide: it " <> Enum.join(reasons, "; it ")}
  end

  defp escalation(_root, _settings, _by, _change, _plan), do: nil

  defp guard_reasons(root, change) do
    case Guards.touched(root, change) do
      [] -> []
      ids -> ["modifies the guards #{Enum.join(ids, ", ")}; approve it with --by person"]
    end
  end

  defp write(root, settings, change, {plan, guards}) do
    # A re-approved change keeps its status (verification/FR-1103, verification/FR-1212).
    kept = ["approved" | settings[:reapprove_statuses]]

    if Metadata.text(change.metadata, "status") not in kept,
      do: :ok = Metadata.put!(Path.join(root, change.yaml_path), "status", "approved")

    if guards != [], do: :ok = Metadata.put!(Path.join(root, change.yaml_path), "guards", guards)

    yaml =
      if guards != [] or
           Metadata.text(change.metadata, "status") not in kept,
         do: [change.yaml_path],
         else: []

    applied = Plan.apply!(root, plan)
    tiered = if Tier.write(root, change) == [], do: [], else: [change.tasks_path]
    yaml ++ applied ++ tiered
  end

  defp commit(root, changes, trailers, write, undo) do
    ids = Enum.map(changes, & &1.id)
    dirs = Enum.map(changes, & &1.dir)
    propose(root, ids, dirs)

    if write.() == [] do
      undo.()
      {:ok, nil}
    else
      git!(root, ["add", "-A", "--" | dirs])

      message =
        subject("Approve", ids) ++ [Enum.map_join(trailers, "\n", fn {k, v} -> "#{k}: #{v}" end)]

      env = [
        {"GATEHOUSE_PERSON_TASK", "1"},
        {"GATEHOUSE_NARROWED_BY", narrowed_by(Map.new(trailers))}
      ]

      case git(root, commit_args(message, dirs), env) do
        {_, 0} ->
          {:ok, git!(root, ["rev-parse", "HEAD"]) |> String.trim()}

        {output, status} ->
          undo.()
          {:error, "git commit exited #{status}, and nothing is changed:\n#{String.trim(output)}"}
      end
    end
  end

  # verification/FR-9170: the commit's hooks run before its trailers can be read.
  defp narrowed_by(%{"Approval-Kind" => "narrowing", "Approved-By" => by}), do: by
  defp narrowed_by(_trailers), do: nil

  # ⚠️ Without hooks: a gate red for the want of the approval would refuse this commit.
  defp propose(root, ids, dirs) do
    if git!(root, ["status", "--porcelain", "--" | dirs]) != "" do
      git!(root, ["add", "-A", "--" | dirs])
      git!(root, ["-c", "core.hooksPath=/dev/null" | commit_args(subject("Propose", ids), dirs)])
    end
  end

  defp commit_args(message, dirs),
    do: ["commit", "-q", "-m", Enum.join(message, "\n\n"), "--" | dirs]

  # ⚠️ The commit-msg hook holds a subject to 72 characters: ids that do not fit are
  # counted in the subject and listed one per line in the body.
  @subject_limit 72

  defp subject(verb, ids) do
    named = verb <> " " <> Enum.join(ids, ", ")

    if String.length(named) <= @subject_limit do
      [named]
    else
      count = if length(ids) == 1, do: "1 change", else: "#{length(ids)} changes"
      [verb <> " " <> count, Enum.map_join(ids, "\n", &("- " <> &1))]
    end
  end

  defp trailers(by, person, extra) do
    keys = Enum.map(extra, &elem(&1, 0))
    Enum.reject(trailers(by, person), fn {k, _} -> k in keys end) ++ extra
  end

  defp trailers(:person, person),
    do: [{"Approved-By", "person"}, {"Approval-Rule", "by-name"}, {"Person", person}]

  defp trailers(:orchestrator, person),
    do: [
      {"Approved-By", "orchestrator"},
      {"Approval-Rule", "outside-the-escalation-list"},
      {"Person", person}
    ]

  defp trailers({:rule, rule}, person),
    do: [{"Approved-By", "runner"}, {"Approval-Rule", rule}, {"Person", person}]

  defp git!(root, args) do
    case git(root, args) do
      {output, 0} -> output
      {output, status} -> raise "git #{Enum.join(args, " ")} exited #{status}: #{output}"
    end
  end

  defp git(root, args, env \\ []) do
    env = Gatehouse.Config.child_env() ++ env
    System.cmd("git", args, cd: root, stderr_to_stdout: true, env: env)
  end
end
