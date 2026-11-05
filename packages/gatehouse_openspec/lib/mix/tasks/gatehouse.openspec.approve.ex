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
  `critical` change, and a proposed contract naming a resource or app its
  proposal does not.

  An `in-progress` change that holds a proposed contract is approved too
  (`verification/FR-1108`): as an amendment when it has a `contract.yaml`,
  which the proposed file replaces, or as a retroactive approval when it
  has none and a task is ticked. Its status stays `in-progress`, and the
  commit carries `Approval-Kind: amendment` or `retroactive`. Every other
  check, and the orchestrator's refusals, apply as to a draft.

  `--check` is the dry run a spec lane runs before it hands a change
  back: it decides as the approval would, for any actor, names each
  change it would approve or leave and why, writes and commits nothing,
  and exits non-zero when one would not be approved.

      mix gatehouse.openspec.approve CHANGE...
      mix gatehouse.openspec.approve CHANGE... --commit   # one commit, with Approved-By: trailers
      mix gatehouse.openspec.approve CHANGE... --by orchestrator --commit
      mix gatehouse.openspec.approve CHANGE... --by orchestrator --check   # dry run, any actor
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Approve

  @impl Mix.Task
  def run(argv) do
    {opts, names} =
      OptionParser.parse!(argv, strict: [commit: :boolean, by: :string, check: :boolean])

    actor = Gatehouse.Actor.current()
    check? = opts[:check] || false

    if check? and opts[:commit],
      do: Mix.raise("openspec approve: --check writes nothing, so it takes no --commit")

    if actor in [:agent, :runner] and not check?,
      do: Mix.raise("openspec approve: GATEHOUSE_ACTOR is #{actor}; only a person approves here")

    if names == [], do: Mix.raise("openspec approve: name the changes to approve")

    by =
      case opts[:by] || "person" do
        "person" -> :person
        "orchestrator" -> :orchestrator
        other -> Mix.raise("openspec approve: --by is person or orchestrator, not #{other}")
      end

    case Approve.approve(Gatehouse.Config.root(), names,
           by: by,
           actor: actor,
           commit: opts[:commit] || false,
           check: check?
         ) do
      {:ok, result} -> report(result, check?)
      {:error, reason} -> Mix.raise("openspec approve: " <> reason)
    end
  end

  defp report(%{approved: approved, refused: refused, commit: commit}, check?) do
    verb = if check?, do: "would approve", else: "approved"
    for id <- approved, do: Mix.shell().info("#{verb} #{id}")
    if commit, do: Mix.shell().info("committed #{String.slice(commit, 0, 12)}")

    case refused do
      [] ->
        :ok

      _ ->
        Mix.raise("""
        openspec approve: #{length(refused)} #{if check?, do: "would not be approved", else: "not approved"}:
        #{Enum.map_join(refused, "\n", fn {id, why} -> "  #{id}  #{why}" end)}
        """)
    end
  end
end
