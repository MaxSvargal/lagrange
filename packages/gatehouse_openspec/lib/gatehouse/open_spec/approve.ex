defmodule Gatehouse.OpenSpec.Approve do
  @moduledoc """
  Approves changes by name (`verification/FR-1008`). Each named change that
  validates strictly and passes the status check is set to `approved`
  through `Gatehouse.OpenSpec.Metadata`, and its proposed contract, when
  `openspec: [proposed_contract:]` names one, becomes its `contract.yaml`.
  A change that fails is named with the reason and left as it was; the
  rest are approved. With `commit: true` the run is one commit whose
  trailers name who approved, under which rule, and the person.

  An `in-progress` change that holds a proposed contract is approved as an
  amendment (`verification/FR-1108`): the proposed file replaces its
  `contract.yaml`, or becomes it when the change has none and a task is
  already ticked, which is a retroactive approval. Its status is not
  touched, and the commit's `Approval-Kind:` trailer names `amendment` or
  `retroactive`. Every other check applies as it does to a draft. An
  `in-progress` change with no proposed contract has nothing to approve.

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
  and `check:` (`false`): with `true` it decides the same way for any
  actor, writes nothing and commits nothing, so `approved:` names what
  would be approved. It returns `{:ok, %{approved:, refused:, commit:, kinds:}}`,
  `kinds` mapping each approved id to `:initial`, `:amendment` or `:retroactive`,
  or `{:error, reason}` when the actor may not approve this way; nothing
  is written then. Its only caller is `mix gatehouse.openspec.approve` until the
  runner's plan approval calls it, so it carries `@doc false` under the
  package surface rule (`testing/FR-305`).
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{Escalation, Metadata, ProposedContract, Status, Tree, Validity}

  @type by :: :person | :orchestrator | {:rule, String.t()}
  @type kind :: :initial | :amendment | :retroactive
  @type result :: %{
          approved: [String.t()],
          refused: [{String.t(), String.t()}],
          commit: String.t() | nil,
          kinds: %{String.t() => kind()}
        }

  @doc false
  @spec approve(Path.t(), [String.t()], keyword()) :: {:ok, result()} | {:error, String.t()}
  def approve(root, names, opts \\ []) do
    by = Keyword.get(opts, :by, :person)
    actor = Keyword.get_lazy(opts, :actor, &Gatehouse.Actor.current/0)

    check? = Keyword.get(opts, :check, false)

    with :ok <- if(check?, do: allowed(:person, by), else: allowed(actor, by)),
         {:ok, person} <- if(check?, do: {:ok, nil}, else: person(root, by, opts[:person])) do
      settings = Gatehouse.OpenSpec.settings(root)
      tree = Tree.load(root, settings)
      changes = Map.new(tree.changes, &{&1.id, &1})
      rows = Map.new(Status.rows(tree, settings), &{&1.id, &1})

      {approved, refused} =
        names
        |> Enum.uniq()
        |> Enum.map(&{&1, refusal(root, settings, by, changes[&1], rows[&1], &1)})
        |> Enum.split_with(fn {_name, reason} -> reason == nil end)

      approved = for {name, nil} <- approved, do: changes[name]
      kinds = Map.new(approved, &{&1.id, kind(root, settings, &1)})
      paths = if check?, do: [], else: Enum.flat_map(approved, &write(root, settings, &1))

      extra = kind_trailer(kinds) ++ Keyword.get(opts, :trailers, [])

      commit =
        if opts[:commit] && paths != [],
          do: commit(root, approved, by, person, extra),
          else: nil

      {:ok,
       %{approved: Enum.map(approved, & &1.id), refused: refused, commit: commit, kinds: kinds}}
    end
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

  defp person(_root, {:rule, rule}, nil),
    do:
      {:error,
       "approving by the rule #{rule} names the person whose approval it carries (person:)"}

  defp person(_root, _by, person) when is_binary(person), do: {:ok, person}

  defp person(root, _by, nil) do
    name = git_config(root, "user.name")
    email = git_config(root, "user.email")
    {:ok, Enum.join(Enum.reject([name, email && "<#{email}>"], &is_nil/1), " ")}
  end

  defp git_config(root, key) do
    case System.cmd("git", ["config", key], cd: root, stderr_to_stdout: true) do
      {value, 0} -> String.trim(value)
      _ -> nil
    end
  end

  defp refusal(_root, _settings, _by, nil, _row, name), do: "no open change named #{name}"

  defp refusal(root, settings, by, change, row, _name) do
    status = Metadata.text(change.metadata, "status")

    cond do
      row.verdict not in [:ok, :draft_with_work] ->
        "status check: " <> Status.reason(row, settings)

      status == "in-progress" and not amendable?(root, settings, change) ->
        in_progress_refusal(root, settings, change)

      status not in ["draft", "approved", "in-progress"] ->
        "is #{status}; only a draft is approved"

      true ->
        case Validity.change(root, change.id, settings[:validate]) do
          :ok ->
            proposed_refusal(root, settings, change) || escalation(root, settings, by, change)

          {:error, reason} ->
            "openspec validate --strict: " <> reason
        end
    end
  end

  # A change at work is approved only by its proposed contract: as an
  # amendment of the one it has, or as the first one, after the fact, when a
  # task is already ticked (`verification/FR-1108`).
  defp amendable?(root, settings, change) do
    proposed?(root, settings, change) and
      (contract?(root, change) or ticked?(change))
  end

  defp in_progress_refusal(root, settings, change) do
    if proposed?(root, settings, change),
      do: "is in-progress, holds no contract and has no ticked task; nothing was done to approve",
      else: "is in-progress; only a draft is approved"
  end

  defp proposed?(root, settings, change) do
    case settings[:proposed_contract] do
      nil -> false
      path -> File.regular?(Path.join([root, change.dir, path]))
    end
  end

  defp contract?(root, change), do: File.regular?(Path.join([root, change.dir, "contract.yaml"]))

  defp ticked?(change),
    do: Enum.any?(Gatehouse.OpenSpec.Tasks.parse(change.tasks), &(&1.box == :ticked))

  defp kind(root, settings, change) do
    cond do
      Metadata.text(change.metadata, "status") != "in-progress" -> :initial
      not proposed?(root, settings, change) -> :initial
      contract?(root, change) -> :amendment
      true -> :retroactive
    end
  end

  defp kind_trailer(kinds) do
    case kinds |> Map.values() |> Enum.reject(&(&1 == :initial)) |> Enum.uniq() |> Enum.sort() do
      [] -> []
      named -> [{"Approval-Kind", Enum.join(named, ", ")}]
    end
  end

  defp proposed_refusal(root, settings, change) do
    case ProposedContract.change_findings(root, settings, change) do
      [] -> nil
      findings -> "proposed contract: " <> Enum.map_join(findings, "; ", & &1.message)
    end
  end

  defp escalation(root, settings, :orchestrator, change) do
    case Escalation.reasons(root, settings, change) do
      [] -> nil
      reasons -> "the person's to decide: it " <> Enum.join(reasons, "; it ")
    end
  end

  defp escalation(_root, _settings, _by, _change), do: nil

  defp write(root, settings, change) do
    status =
      if Metadata.text(change.metadata, "status") == "draft" do
        :ok = Metadata.put!(Path.join(root, change.yaml_path), "status", "approved")
        [change.yaml_path]
      else
        []
      end

    status ++ move_contract(root, settings[:proposed_contract], change)
  end

  defp move_contract(_root, nil, _change), do: []

  defp move_contract(root, proposed, change) do
    from = Path.join(change.dir, proposed)
    to = Path.join(change.dir, "contract.yaml")

    if File.regular?(Path.join(root, from)) do
      File.rename!(Path.join(root, from), Path.join(root, to))
      dir = Path.dirname(from)
      if dir != change.dir, do: File.rmdir(Path.join(root, dir))
      [from, to]
    else
      []
    end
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
