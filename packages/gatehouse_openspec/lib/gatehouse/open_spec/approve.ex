defmodule Gatehouse.OpenSpec.Approve do
  @moduledoc """
  Approves changes by name (`verification/FR-1008`). Each named change that
  validates strictly and passes the status check is set to `approved`
  through `Gatehouse.OpenSpec.Metadata`, and its proposed contract, when
  `openspec: [proposed_contract:]` names one, becomes its `contract.yaml`.
  A change that fails is named with the reason and left as it was; the
  rest are approved. With `commit: true` the run is one commit whose
  trailers name who approved, under which rule, and the person.
  A change that holds a `contract.yaml` is approved again only when its
  proposed contract widens it, and its commit carries `Approval-Kind:` and
  `Amends:` (`verification/FR-1210` to `verification/FR-1212`,
  `Gatehouse.OpenSpec.Approve.Amendment`).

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
  `reapprove:` (`false`): with `true` an `in-progress` change is approved
  on the same conditions as a draft and keeps its status, so an amended
  proposed contract becomes its `contract.yaml` (`verification/FR-1103`),
  a change whose delta modifies or removes a requirement of
  `openspec/guards.txt` is refused for `:orchestrator` and, approved by a
  person, records them as `guards:` in its `.openspec.yaml`, listed in the
  result's `guards:` map (`verification/FR-1188`),
  `narrow:` (`false`): with `true` a person approves a narrower contract of
  one change whose accepted SCRs cover each narrowed element
  (`verification/FR-1213`), and `check:` (`false`): with `true` it decides the same way for any
  actor, writes nothing and commits nothing, so `approved:` names what
  would be approved. It returns `{:ok, %{approved:, refused:, fixes:,
  commit:}}`, `fixes:` holding the `Gatehouse.Refusal` key of each refused
  change in order (`verification/FR-1102`), `ready:` the `Gatehouse.OpenSpec.Ready`
  findings of each approved change (`verification/FR-1178`), `unbacked:` a line for each of
  their unbacked `depends_on` edges (`verification/FR-1294`), or `{:error, reason}` when
  the actor may not approve this way; nothing is written then. Its callers
  are `mix gatehouse.openspec.approve` and the coding loop's plan approval.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{
    DependencyMet,
    Escalation,
    Guards,
    Metadata,
    ProposedContract,
    Ready,
    Status,
    Tasks,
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

    with :ok <- narrow_allowed(narrow?, actor, by, names),
         :ok <- if(check?, do: allowed(:person, by), else: allowed(actor, by)),
         {:ok, person} <- if(check?, do: {:ok, nil}, else: person(root, by, opts[:person])),
         :ok <- commit_text(opts, person) do
      settings = Gatehouse.OpenSpec.settings(root)
      tree = Tree.load(root, settings)
      changes = Map.new(tree.changes, &{&1.id, &1})
      rows = Map.new(Status.rows(tree, settings), &{&1.id, &1})

      {approved, refused} =
        names
        |> Enum.uniq()
        |> Enum.map(
          &{&1, refusal(root, settings, {by, reapprove?, narrow?}, changes[&1], rows[&1], &1)}
        )
        |> Enum.split_with(fn {_name, reason} -> reason == nil end)

      approved = for {name, nil} <- approved, do: changes[name]

      amended =
        for c <- approved, File.regular?(Path.join([root, c.dir, "contract.yaml"])), do: c.id

      guards =
        for c <- approved, ids = Guards.touched(root, c), ids != [], into: %{}, do: {c.id, ids}

      paths =
        if check?,
          do: [],
          else: Enum.flat_map(approved, &write(root, settings, &1, guards[&1.id] || [], narrow?))

      commit =
        if opts[:commit] && paths != [],
          do:
            commit(
              root,
              approved,
              by,
              person,
              amendment(amended, narrow?) ++ Keyword.get(opts, :trailers, [])
            ),
          else: nil

      {:ok,
       %{
         approved: Enum.map(approved, & &1.id),
         refused: for({name, {_key, why}} <- refused, do: {name, why}),
         fixes: for({_name, {key, _why}} <- refused, do: key),
         ready: Enum.flat_map(approved, &Ready.change(root, &1.id)),
         unbacked: unbacked(tree, settings, approved),
         guards: guards,
         commit: commit
       }}
    end
  end

  # verification/FR-1294: the unbacked edges of each approved change, as lines.
  defp unbacked(tree, settings, approved) do
    ids = MapSet.new(approved, & &1.id)

    for edge <- DependencyMet.unbacked(tree, settings),
        edge.change.id in ids,
        do: Status.unbacked_message(edge)
  end

  # verification/FR-1213: a narrowing is one person's decision on one change.
  defp narrow_allowed(false, _actor, _by, _names), do: :ok

  defp narrow_allowed(true, actor, by, names) do
    if by == :person and actor not in [:agent, :runner] and length(Enum.uniq(names)) == 1,
      do: :ok,
      else:
        {:error,
         "--narrow is a person's approval of one change, " <>
           "not #{inspect(by)} as #{actor} for #{length(Enum.uniq(names))} changes"}
  end

  # verification/FR-1212: an approval of a change that held a contract.yaml.
  defp amendment([], _narrow?), do: []

  defp amendment(ids, narrow?) do
    kind = if narrow?, do: "narrowing", else: "amendment"
    [{"Approval-Kind", kind} | Enum.map(ids, &{"Amends", &1})]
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
  defp commit_text(opts, person) do
    rows = [{"Person", person} | Keyword.get(opts, :trailers, [])]

    bad =
      for {key, value} <- rows,
          is_binary(value),
          match?({:error, _}, Gatehouse.MessageCheck.text("#{key}: #{value}")),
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

  defp refusal(root, settings, {by, reapprove?, narrow?}, change, row, _name) do
    status = Metadata.text(change.metadata, "status")
    reapprovable = settings[:reapprove_statuses]

    cond do
      row.verdict not in [:ok, :draft_with_work] ->
        {"approve.status_check", "status check: " <> Status.reason(row, settings)}

      status in reapprovable and not reapprove? ->
        {"approve.in_progress", "is #{status}; only a draft is approved"}

      status not in ["draft", "approved" | reapprovable] ->
        {"approve.not_draft", "is #{status}; only a draft is approved"}

      true ->
        case Validity.change(root, change.id, settings[:validate]) do
          :ok ->
            contract_refusal(root, settings, change) || proposed_refusal(root, settings, change) ||
              Gatehouse.OpenSpec.Approve.Amendment.refusal(root, settings, change, narrow?) ||
              escalation(root, settings, by, change)

          {:error, reason} ->
            {"approve.invalid", "openspec validate --strict: " <> reason}
        end
    end
  end

  defp contract_refusal(root, settings, change) do
    proposed = settings[:proposed_contract]

    if proposed && Metadata.text(change.metadata, "skip_specs") != "true" &&
         Tasks.parse(change.tasks) != [] &&
         not File.regular?(Path.join([root, change.dir, proposed])) &&
         not File.regular?(Path.join([root, change.dir, "contract.yaml"])) do
      {"approve.no_contract",
       "has tasks and no #{proposed}: write #{Path.join(change.dir, proposed)} with status draft, " <>
         "level, version, requires, resources and the scenarios with id, test and app (verification/FR-1187)"}
    end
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

  defp escalation(root, settings, :orchestrator, change) do
    case Escalation.reasons(root, settings, change) ++ guard_reasons(root, change) do
      [] ->
        nil

      reasons ->
        {"approve.escalation", "the person's to decide: it " <> Enum.join(reasons, "; it ")}
    end
  end

  defp escalation(_root, _settings, _by, _change), do: nil

  defp guard_reasons(root, change) do
    case Guards.touched(root, change) do
      [] -> []
      ids -> ["modifies the guards #{Enum.join(ids, ", ")}; approve it with --by person"]
    end
  end

  defp write(root, settings, change, guards, narrow?) do
    kept = ["approved" | settings[:reapprove_statuses]]

    # A re-approved change keeps its status (verification/FR-1103, verification/FR-1212).
    if Metadata.text(change.metadata, "status") not in kept,
      do: :ok = Metadata.put!(Path.join(root, change.yaml_path), "status", "approved")

    if guards != [], do: :ok = Metadata.put!(Path.join(root, change.yaml_path), "guards", guards)

    yaml =
      if guards != [] or Metadata.text(change.metadata, "status") not in kept,
        do: [change.yaml_path],
        else: []

    yaml ++ Gatehouse.OpenSpec.Approve.Amendment.move(root, settings, change, narrow?)
  end

  defp commit(root, changes, by, person, extra) do
    dirs = Enum.map(changes, & &1.dir)
    git!(root, ["add", "-A", "--" | dirs])

    message =
      Enum.join(
        subject(Enum.map(changes, & &1.id)) ++
          [Enum.map_join(trailers(by, person) ++ extra, "\n", fn {k, v} -> "#{k}: #{v}" end)],
        "\n\n"
      )

    git!(root, ["commit", "-q", "-m", message, "--" | dirs])
    git!(root, ["rev-parse", "HEAD"]) |> String.trim()
  end

  # A commit subject holds at most 72 characters (docs/commit-conventions.md,
  # enforced by the commit-msg hook). Ids that do not fit are counted in the
  # subject and listed one per line in the body.
  @subject_limit 72

  defp subject(ids) do
    named = "Approve " <> Enum.join(ids, ", ")

    if String.length(named) <= @subject_limit do
      [named]
    else
      count = if length(ids) == 1, do: "1 change", else: "#{length(ids)} changes"
      ["Approve " <> count, Enum.map_join(ids, "\n", &("- " <> &1))]
    end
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
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {output, 0} -> output
      {output, status} -> raise "git #{Enum.join(args, " ")} exited #{status}: #{output}"
    end
  end
end
