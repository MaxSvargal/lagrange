defmodule Mix.Tasks.Gatehouse.Openspec.Approve do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Approves the named changes, in one commit with --commit"
  @moduledoc """
  Approves each named change that validates strictly and passes the
  status check, moving its proposed contract into `contract.yaml`, as
  `Gatehouse.OpenSpec.Approve` does (`verification/FR-1008`). A change that
  fails is named with its reason and stays as it was; the others are
  approved. It refuses to run when `GATEHOUSE_ACTOR` is `agent` or
  `runner`. `--by orchestrator` marks an approval the orchestrator makes
  without asking the person, and leaves to the person, naming the reason,
  a change that edits the principles or the OpenSpec settings, a
  `critical` change, one whose `autonomy:` is `human-authored` or `human`
  (`verification/FR-1115`), and a proposed contract naming a resource or
  app its proposal does not.

  `--reapprove` approves an `approved` or `in-progress` change on the same
  conditions and keeps its status, moving its amended proposed contract into
  `contract.yaml` (`verification/FR-1103`); without it such a change is
  refused, and an approved one with nothing in its proposed folder always
  (`verification/FR-1116`). A contract test written after approval waits in
  the proposed tests folder and moves the same way when the contract names it
  (`verification/FR-1117`). A change that already holds a `contract.yaml` is
  amended only when its proposed contract widens the approved one
  (`verification/FR-1212`): each approved scenario keeps every key
  it has (`verification/FR-12278`), and the comparator `openspec: [contract_comparator:]` names judges
  each other key and each replaced `contract/` file additive; else
  `approve.narrows`. The commit carries `Approval-Kind: amendment` and
  `Amends: CHANGE`. `openspec: [reapprove_statuses:]` lists the statuses
  `--reapprove` takes (default `in-progress`), and the files under
  `openspec: [proposed_contract_dir:]` move beside `contract.yaml`
  (`verification/FR-1211`).

  `--narrow` lets a person approve a narrowing of each change named
  (`verification/FR-1213`) when an accepted SCR in its `scr/` names each
  narrowed element on a `Covers:` line: `contract.yaml#<scenario id>`,
  `contract.yaml#<key>` or `contract/<path>`. Covered `contract/` files the
  proposed directory lacks are removed, and the commit carries
  `Approval-Kind: narrowing`. It is refused with `approve.narrow_actor` for
  an `agent` or `runner` actor, and with `approve.narrow_scr` naming each
  uncovered element; one change refused refuses the whole call. `--by
  orchestrator` is refused too, unless the product sets
  `openspec: [orchestrator_narrows: [except: NAMES]]`; it then signs what
  `Gatehouse.OpenSpec.Approve.Narrowing` does not leave to the person.

  A change whose spec delta modifies or removes a requirement listed in
  `openspec/guards.txt` is printed as `guards CHANGE: IDS` and recorded in
  its `.openspec.yaml` as `guards:`; `--by orchestrator` refuses it, naming
  the ids and `--by person` (`verification/FR-1188`).

  Each approved change is read against the tree before its first turn
  (`verification/FR-1178`): a line `ready: CHANGE TASK: LEVEL: MESSAGE` names
  each Mix task its Verify text names that the tree does not define, each
  wait on an open change, each open dependency and each missing estimate;
  none of them refuses the approval. A line `unbacked: ...` names each
  `depends_on` edge the change neither cites nor names in its proposal
  (`verification/FR-1294`); it does not refuse the approval either.

  `--check` is the dry run a spec lane runs before it hands a change
  back: it decides as the approval would, for any actor, makes the commit
  with its hooks on a throwaway clone, names each change it would approve
  or leave and why, writes and commits nothing here, and exits non-zero
  when one would not be approved (`verification/FR-9172`).

  `--commit` first commits, without hooks, what HEAD lacks of the approved
  changes, so the commit's gate runs once, on the approval of them all. A
  refused commit puts the files, the index and HEAD back.

  `--trailer "Co-Authored-By: NAME <EMAIL>"`, repeatable, adds that line to
  the commit; any other key is refused (`verification/FR-12280`).

  Each refusal appends a row to the friction ledger (`Gatehouse.Friction`,
  `verification/FR-1106`).

      mix gatehouse.openspec.approve CHANGE...
      mix gatehouse.openspec.approve CHANGE... --commit   # one commit, with Approved-By: trailers
      mix gatehouse.openspec.approve CHANGE... --by orchestrator --commit
      mix gatehouse.openspec.approve CHANGE --reapprove --commit   # an amended in-progress change
      mix gatehouse.openspec.approve CHANGE --narrow --reapprove --commit   # a narrowing an SCR covers
      mix gatehouse.openspec.approve CHANGE... --by orchestrator --check   # dry run, any actor
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Approve

  @impl Mix.Task
  def run(argv) do
    {opts, names} =
      OptionParser.parse!(argv,
        strict: [
          commit: :boolean,
          by: :string,
          check: :boolean,
          reapprove: :boolean,
          narrow: :boolean,
          trailer: :keep
        ]
      )

    actor = Gatehouse.Actor.current()
    check? = opts[:check] || false
    narrow? = opts[:narrow] || false

    if check? and opts[:commit],
      do: refuse("--check writes nothing, so it takes no --commit", "approve.usage")

    if actor in [:agent, :runner] and not check? and not narrow?,
      do: refuse("GATEHOUSE_ACTOR is #{actor}; only a person approves here", "approve.actor")

    if names == [], do: refuse("name the changes to approve", "approve.usage")

    by =
      case opts[:by] || "person" do
        "person" -> :person
        "orchestrator" -> :orchestrator
        other -> refuse("--by is person or orchestrator, not #{other}", "approve.usage")
      end

    trailers = opts |> Keyword.get_values(:trailer) |> Enum.map(&trailer/1)

    case Approve.approve(Gatehouse.Config.root(), names,
           by: by,
           actor: actor,
           commit: opts[:commit] || false,
           check: check?,
           reapprove: opts[:reapprove] || false,
           narrow: narrow?,
           trailers: trailers
         ) do
      {:ok, result} -> report(result, check?)
      {:error, reason} -> refuse(reason, "approve.usage")
    end
  end

  # One line only: a second one would be a trailer nobody checked.
  defp trailer(line) do
    case Regex.run(~r/\A(Co-Authored-By): (\S[^\r\n]*)\z/, line, capture: :all_but_first) do
      [key, value] ->
        {key, value}

      nil ->
        refuse(
          "trailer `#{line}` is not one line `Co-Authored-By: ...`; drop it",
          "approve.usage"
        )
    end
  end

  defp report(
         %{
           approved: approved,
           refused: refused,
           fixes: fixes,
           commit: commit,
           ready: ready,
           unbacked: unbacked,
           guards: guards
         },
         check?
       ) do
    verb = if check?, do: "would approve", else: "approved"
    for id <- approved, do: Mix.shell().info("#{verb} #{id}")

    for {id, ids} <- Enum.sort(guards),
        do: Mix.shell().info("guards #{id}: " <> Enum.join(ids, ", "))

    for finding <- ready,
        do: Mix.shell().info("ready: " <> Gatehouse.OpenSpec.Ready.describe(finding))

    for line <- unbacked, do: Mix.shell().info("unbacked: " <> line)

    if commit, do: Mix.shell().info("committed #{String.slice(commit, 0, 12)}")

    case refused do
      [] ->
        :ok

      _ ->
        record(Enum.map(fixes, &Gatehouse.Refusal.friction/1))

        Mix.raise("""
        openspec approve: #{length(refused)} #{if check?, do: "would not be approved", else: "not approved"}:
        #{Enum.map_join(refused, "\n", fn {id, why} -> "  #{id}  #{why}" end)}
        #{Gatehouse.Refusal.lines(fixes)}
        """)
    end
  end

  # verification/FR-1102: a refusal ends with its `fix:` line, and
  # verification/FR-1106: it appends a friction row with the same key.
  defp refuse(why, key) do
    record([Gatehouse.Refusal.friction(key)])
    Mix.raise("openspec approve: " <> why <> "\n" <> Gatehouse.Refusal.fix(key))
  end

  defp record(refusals),
    do: Gatehouse.Friction.record(Gatehouse.Config.root(), "approve", refusals)
end
