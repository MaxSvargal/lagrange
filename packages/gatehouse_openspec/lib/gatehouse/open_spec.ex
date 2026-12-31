defmodule Gatehouse.OpenSpec do
  use Boundary, check: [in: false, out: false]

  @moduledoc """
  The OpenSpec process checks (`verification/FR-068`). Claims `openspec:`
  in `.gatehouse.exs`; its keys are listed at `settings/1`.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Config.Section
  @behaviour Gatehouse.Check

  @defaults [
    root: "openspec",
    trees: ["."],
    source_dirs: ["lib", "test/support"],
    sources: [],
    unlinked: nil,
    coverage: nil,
    bytes: nil,
    spec_cap: nil,
    design_bytes: nil,
    lock: nil,
    refs: nil,
    cited: nil,
    upstream: [],
    validate: ["openspec", "validate", "--all", "--no-interactive"],
    tolerated_invalid: [],
    statuses: ~w(draft approved in-progress verified archived),
    renames: %{"proposed" => "draft", "complete" => "in-progress"},
    graders: nil,
    misfiled_contracts: [],
    tolerated_contracts: [],
    mutate: "mix gatehouse.mutate",
    proposed_contract: nil,
    proposed_contract_dir: nil,
    contract_comparator: nil,
    reapprove_statuses: ["in-progress"],
    orchestrator_narrows: nil,
    streams: nil,
    metadata_keys: [],
    milestones: [],
    freeze: [],
    tick_requires: [],
    task_families: [],
    task_family_exit: "by hand",
    unrecorded_ceiling: nil,
    no_behavior: [],
    removed_files: nil,
    consumer_roots: [],
    metric_from: nil,
    placement: [],
    change_files: [],
    ash_sync: [],
    archive_ready: [],
    ash_verify: [],
    metrics_targets: "metrics.tsv",
    chain_ceilings: [],
    scr_statuses: %{},
    scr: [],
    person_markers: [],
    tiers: [:gate, :mechanical, :standard, :deep],
    deep_capabilities: [],
    tenant_fields: ["tenant_id"],
    id_remote: "server",
    debt: [],
    pair_threshold: 30.0,
    person_gated: [],
    standing_permissions: []
  ]

  @impl true
  def key, do: :openspec

  @impl true
  def validate(section),
    do:
      section
      |> Keyword.validate!(@defaults)
      |> Gatehouse.OpenSpec.PersonGate.validate!()
      |> Gatehouse.OpenSpec.Approve.Narrowing.validate!()

  @impl true
  def paths,
    do: [
      [:root],
      [:trees],
      [:sources],
      [:unlinked],
      [:coverage],
      [:bytes],
      [:lock],
      [:refs],
      [:cited]
    ]

  @doc false
  @spec stores() :: [map()]
  def stores,
    do: Gatehouse.Store.table(Application.app_dir(:gatehouse_openspec, "priv/stores.tsv"))

  @impl Gatehouse.Config.Section
  def handback(merged, root, base), do: Gatehouse.OpenSpec.Renumber.run(merged, root, base)

  @impl Gatehouse.Config.Section
  def task_tests(root, base), do: Gatehouse.OpenSpec.TaskTests.files(root, base)

  @impl Gatehouse.Config.Section
  def readonly_written(root, fork, paths),
    do:
      Enum.reduce(
        [
          &Gatehouse.OpenSpec.ArchiveMove.written(root, fork, &1),
          &Gatehouse.OpenSpec.ApproveReplay.written(root, fork, &1),
          &Gatehouse.OpenSpec.ApproveReplay.staged(root, &1),
          &Gatehouse.OpenSpec.AshSync.written(root, fork, &1)
        ],
        [],
        &(&2 ++ &1.(paths -- &2))
      )

  @doc """
  The `openspec:` section under `root` with its defaults filled in. Keys:

  * `root` -- the OpenSpec directory, `"openspec"` by default.
  * `trees` -- directories that are, or hold, projects with a `test/`
    directory (`["."]` for a single project, `["apps"]` for an umbrella).
  * `source_dirs` -- each project's directories a test key may name a
    module in; `sources` -- further directories under the root.
  * `unlinked` -- the baseline of scenarios no test keys yet.
  * `coverage` -- the map whose tab-separated rows, a product scenario id
    and a platform id, count the scenario as linked while an `upstream:`
    root's living specs hold the platform id (`verification/FR-1006`); `nil`, none.
  * `spec_cap` -- the one size, in bytes, every living `spec.md` is
    reported over (`verification/FR-071`); `bytes` -- the per-spec rows
    read while no cap is set; `design_bytes` -- the limit, in bytes, of
    each open change's `design.md`.
  * `lock` -- the obligation lock of the living requirements.
  * `refs` -- the baseline of backticked names a living spec may leave unresolved.
  * `cited` -- the ceiling, per namespace, of requirement ids the source
    cites and no spec holds.
  * `upstream` -- roots of the projects this one builds on, whose living
    requirements and scenarios a test key, and whose source modules a
    subject, may name.
  * `validate` -- the command that validates the tree, `tolerated_invalid`
    the names it may reject.
  * `statuses` and `renames` -- the `status:` vocabulary, and the words
    `mix gatehouse.openspec.status --fix` rewrites.
  * `graders` -- globs of the files whose `source_of(Module)` references
    are checked; `misfiled_contracts` and `tolerated_contracts` -- globs
    of contract tests filed outside their change, and those let stand.
  * `mutate` -- the command a survivor's task names.
  * `proposed_contract` -- the path, relative to a change folder, where a
    draft keeps its contract before approval; `nil`, a draft has none
    (`verification/FR-1024`).
  * `proposed_contract_dir` -- the directory, relative to a change folder,
    where a draft keeps its contract tests beside the proposed contract;
    approval moves its files to the same path less the proposed contract's
    directory, `proposed/contract/` to `contract/` (`verification/FR-1211`);
    `nil`, a draft has none.
  * `contract_comparator` -- the module implementing
    `Gatehouse.OpenSpec.ContractComparator` that judges an amendment of an
    approved contract (`verification/FR-1212`); `nil`,
    `Gatehouse.OpenSpec.ContractComparator.Lines`.
  * `reapprove_statuses` -- the statuses `--reapprove` approves again and
    keeps (`verification/FR-1212`), `["in-progress"]` by default.
  * `orchestrator_narrows` -- `[except: NAMES]` lets `--by orchestrator`
    sign a narrowing an accepted SCR covers (`verification/FR-1213`); the
    capabilities and apps in `except:`, those in `deep_capabilities:` and what
    `Gatehouse.OpenSpec.Approve.Narrowing` lists stay the person's; `nil`, all
    of them do.
  * `streams` -- the `stream:` names a change may carry; `nil`, any.
  * `metadata_keys` -- the top-level `.openspec.yaml` keys this product adds
    to the dialect's list (`verification/FR-1271`); `[]`, none.
  * `freeze` -- the capabilities that do not grow (`testing/FR-931`); `[]`, none.
  * `milestones` -- each milestone's name and what a person sees when it
    is reached, as `[m1: "a company with its warehouses"]`
    (`verification/FR-1011`).
  * `tick_requires` -- the lines a task ticked in an agent's diff carries
    under it, as `["Caught-by:"]` (`verification/FR-1004`); `[]`, none.
  * `task_families` -- `{NAME, PATTERN}` tuples, as `{"screens", "*Live"}`, of the
    modules a declaration replaces (`verification/FR-12283`), and `task_family_exit` --
    the word of the marker `{by hand: NAME, REASON}` that lets a task write one;
    `[]`, none.
  * `unrecorded_ceiling` -- the file, relative to the root, of the number of ticked
    tasks allowed with neither a `Fault-injection:` line nor a no-behavior marker, the archive's
    included, which `task_ledger` counts (`verification/FR-12284`); `nil`, no count.
  * `no_behavior` -- the words, as `["docs only"]`, that open a task's no-behavior
    marker beside the built-in ones (`verification/FR-12284`); `[]`, none.
  * `removed_files` -- the file, relative to the root, listing one deliberately
    deleted path per line, which `mix gatehouse.openspec.records` accepts in a
    task record (`verification/FR-1398`); `nil`, none.
  * `consumer_roots` -- directories, relative to the root, a platform
    draft's first consumer path may sit under (`verification/FR-058`).
  * `metric_from` -- the date, `"YYYY-MM-DD"`, from which a new draft declares
    `metric: NAME lower|higher` (`verification/FR-1380`); `nil`, none is judged.
  * `placement` -- `namespaces:`, the platform's module and task prefixes
    a product draft may not name (the four of `verification/FR-1345` by
    default), `products:`, the products a platform draft may not name (the
    basenames of `consumer_roots` by default), and `name:`, this product's
    name in an intake branch (its repository's directory by default).
  * `change_files` -- `extensions:`, `dirs:` and `names:` an open change may
    hold beyond the defaults (`verification/FR-1070`).
  * `ash_sync` -- `capabilities:`, a map of Ash domain to capability, and
    `ceiling:`, the file holding the undescribed-action count
    (`verification/FR-1069`).
  * `archive_ready` -- `verify:`, the Mix task `--verify` runs
    (`verification/FR-1073`).
  * `ash_verify` -- how `mix gatehouse.openspec.ash_verify` reads the product
    (`verification/FR-1077`), its keys listed at
    `Gatehouse.OpenSpec.AshVerify.settings/1`.
  * `id_remote` -- the git remote that holds the id claims, `refs/ids/*`
    (`verification/FR-1158`), `"server"` by default; `nil`, none.
  * `debt` -- the debt ledger's keys (`testing/FR-1439`, `FR-1441`), listed
    at `Gatehouse.OpenSpec.Debt.settings/1`; `[]`, the defaults.
  * `pair_threshold` -- the score of one open change's proposal against
    another above which the two are reported as a pair
    (`verification/FR-9125`), 30.0 by default.
  * `metrics_targets` -- the file, relative to the root, holding the
    weekly report's targets (`verification/FR-1134`), `"metrics.tsv"` by
    default.
  * `chain_ceilings` -- `waiting_share:` and `longest_chain:`, the files,
    relative to the root, holding the two dependency-chain ceilings
    (`verification/FR-1295`), `"blocked_share.ceiling"` and
    `"longest_chain.ceiling"` by default.
  * `scr_statuses` -- a map from a product's own word on an SCR's
    `Status:` line to `proposed`, `accepted`, `rejected` or `superseded`
    (`verification/FR-1121`); `%{}`, the four words only.
  * `scr` -- `[task_headers: [...]]`, the header lines besides `Tasks:` whose
    items name tasks an SCR covers (`verification/FR-9148`); `[]`, none.
  * `person_markers` -- literal texts that mark a task a person does, as
    `["PERSON-COMMIT"]` (`coding-loop/FR-891`): the loop skips such a task
    as attended and `mix gatehouse.needs_person --migrate` rewrites the
    marker to `{person: person/<file>}`; `[]`, none.
  * `tiers` -- the tier names a task's `{tier: NAME}` may carry
    (`verification/FR-9144`); `deep_capabilities` and `tenant_fields` -- the
    capabilities whose scenario ids and the fields whose names put a task on
    `deep` (`verification/FR-9145`).
  * `person_gated` -- the word lists, as `["mix", "lagrange.loop", "accept"]`,
    whose commands the plugin holds until the person answers a question that
    names them (`verification/FR-1139`); `standing_permissions` -- the
    `%{id:, command:, recorded:}` entries, `command` a word list, the main
    session runs with no question (`verification/FR-1140`); `[]`, none.
  """
  def settings(root \\ Gatehouse.Config.root()) do
    settings = validate(Gatehouse.Config.section(:openspec, root))

    Keyword.update!(settings, :graders, fn
      nil -> [Path.join(settings[:root], "changes/*/contract/*.exs")]
      globs -> globs
    end)
  end

  @doc """
  The steps the extension adds to `gate`: to `precommit`, when
  `proposed_contract:` names a path, the diff-scoped `proposed_contract`
  step of `Gatehouse.OpenSpec.ProposedContract` (`verification/FR-1046`).
  """
  @spec steps(atom(), Path.t()) :: [Gatehouse.Step.t()]
  def steps(gate, root \\ Gatehouse.Config.root())

  def steps(:precommit, root) do
    settings = settings(root)

    if settings[:proposed_contract],
      do: [Gatehouse.OpenSpec.ProposedContract.step(settings)],
      else: []
  end

  def steps(_gate, _root), do: []

  @doc "Every check's findings of the full sweep, judged against the baseline (`Gatehouse.OpenSpec.Scope`): the `{:openspec, #{inspect(__MODULE__)}}` gate step."
  @impl Gatehouse.Check
  def findings(root),
    do: root |> Gatehouse.OpenSpec.Scope.judge(:all) |> Enum.flat_map(&elem(&1, 1))

  @impl Gatehouse.Check
  def blocking?, do: false

  @doc "The checks `mix gatehouse.openspec.check` runs, in order."
  def checks do
    [
      Gatehouse.OpenSpec.ChangeShape,
      Gatehouse.OpenSpec.ChangeFiles,
      Gatehouse.OpenSpec.ChangeFolder,
      Gatehouse.Store.Journals,
      Gatehouse.OpenSpec.Consumers,
      Gatehouse.OpenSpec.MetricLine,
      Gatehouse.OpenSpec.Validity,
      Gatehouse.OpenSpec.Ids,
      Gatehouse.OpenSpec.UnreservedIds,
      Gatehouse.OpenSpec.Freeze,
      Gatehouse.OpenSpec.Status,
      Gatehouse.OpenSpec.InferredDependencies,
      Gatehouse.OpenSpec.ProposedContract,
      Gatehouse.OpenSpec.Effect,
      Gatehouse.OpenSpec.TickedWithoutContract,
      Gatehouse.OpenSpec.TaskFamilies,
      Gatehouse.OpenSpec.ContractTestLocation,
      Gatehouse.OpenSpec.ChangePathRefs,
      Gatehouse.OpenSpec.PendingGraders,
      Gatehouse.OpenSpec.ScenarioLinks,
      Gatehouse.OpenSpec.SpecBytes,
      Gatehouse.OpenSpec.DesignBytes,
      Gatehouse.OpenSpec.RaiseDecided,
      Gatehouse.OpenSpec.ArchiveIndex,
      Gatehouse.OpenSpec.ArchiveBinaries,
      Gatehouse.OpenSpec.HostAddresses,
      Gatehouse.OpenSpec.ObligationLock,
      Gatehouse.OpenSpec.SpecRefs,
      Gatehouse.OpenSpec.CitedIds,
      Gatehouse.OpenSpec.CitedIds.Lowered,
      Gatehouse.OpenSpec.ArchivedScenarios,
      Gatehouse.OpenSpec.GraderRefs,
      Gatehouse.OpenSpec.PersonFiles,
      Gatehouse.OpenSpec.ScrStatus,
      Gatehouse.OpenSpec.ApprovedEdits
    ]
  end
end
