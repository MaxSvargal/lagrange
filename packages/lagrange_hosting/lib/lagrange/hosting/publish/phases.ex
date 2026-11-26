defmodule Lagrange.Hosting.Publish.Phases do
  @moduledoc """
  The work of the build, apply and smoke phases of a publish, each a function
  of the run map `Lagrange.Hosting.Workers.DeploymentWorker.deploy/3` threads
  through the walk, answering `{:ok, run}` or `{:error, {phase, output}}`.

  The migrate phase is `Lagrange.Hosting.Publish.Migrate`'s. The order the
  phases run in, and the transition before each, stay the worker's.
  """

  alias Lagrange.Hosting.Probe
  alias Lagrange.Hosting.Publish.Prover
  alias Lagrange.Hosting.Credentials
  alias Lagrange.Hosting.Schema
  alias Lagrange.Hosting
  alias Lagrange.Hosting.AdvisoryLock
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Deployment.Transitions
  alias Lagrange.Hosting.MaterializedApp
  alias Lagrange.Hosting.ProvenVersion
  alias Lagrange.Hosting.Publish.Candidate
  alias Lagrange.Hosting.Publish.Plan
  alias Lagrange.Hosting.Recompute
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Slots
  alias Lagrange.Hosting.Workers.AwaitCapacity
  alias Lagrange.Storage.Repository
  alias Lagrange.Storage.Workspace.Session

  require Logger

  # The branch a published artifact is checked out on in the target workspace.
  # A named ref rather than a detached `HEAD`, for the reason
  # `Repository.publish_ref/3` states at length.
  @published_ref "refs/heads/published"

  # The smoke gate's route. `/` and nothing more: this gate asks whether the
  # deployed application answers at all, and a per-design route list belongs to
  # the generation gate that has the page set in front of it.
  @smoke_routes ["/"]
  @assets_command "if mix help assets.deploy >/dev/null 2>&1; then mix assets.deploy; fi"
  @seeds_command "if [ -f priv/repo/seeds.exs ]; then mix run priv/repo/seeds.exs; fi"

  # Build: move the tree the artifact names into the target workspace, then
  # ask `Probe.compiles/2` whether the application builds.
  #
  # ⚠️ The credential is installed here, before `mix deps.get`:
  # `Schema.step/4` sources the credential file unguarded, and a
  # never-migrated target has none.
  #
  # ⚠️ The serving instance is never built into: every `mix` command runs in
  # the free slot. `slot: nil` is a one-port mechanism that publishes in place.
  @doc """
  Proves the source workspace unless the plan's tree is the source
  environment's proven tree (`sandbox/FR-248`). A proof that committed files
  re-plans and points the deployment at the new artifact.
  """
  @spec prove(map()) :: {:ok, map()} | {:error, {:prove, String.t()}}
  def prove(%{world: world, plan: plan} = run) do
    cond do
      ProvenVersion.proven?(world.source, plan.tree) ->
        {:ok, run}

      is_binary(world[:commit]) ->
        {:error, {:prove, "commit #{world.commit} was never proven in development"}}

      true ->
        world
        |> Map.get_lazy(:prover, fn ->
          fn source, workspace -> Prover.module!().environment(source, workspace) end
        end)
        |> then(& &1.(world.source, world.source_workspace))
        |> proved(run)
    end
  end

  defp proved({:passed, _report}, run) do
    case Repository.tree(run.world.source_workspace) do
      {:ok, tree} when tree == run.plan.tree -> {:ok, run}
      {:ok, _moved} -> replanned(run)
      {:error, reason} -> {:error, {:prove, "the proven tree is unreadable: #{inspect(reason)}"}}
    end
  end

  defp proved({:failed, failure}, _run),
    do: {:error, {:prove, "#{failure["step"]}: #{failure["output"]}"}}

  defp proved({:not_run, reason}, _run),
    do: {:error, {:prove, "the proof could not run: #{inspect(reason)}"}}

  defp replanned(run) do
    with {:ok, plan} <- Plan.plan(run.world),
         {:ok, deployment} <-
           Ash.update(
             run.deployment,
             %{artifact_ref: plan.artifact.id, tier: plan.tier, tier_reason: plan.tier_reason},
             action: :retarget,
             actor: run.world.actor
           ) do
      {:ok, %{run | plan: plan, deployment: deployment}}
    else
      {:error, reason} ->
        {:error, {:prove, "re-planning after the proof failed: #{inspect(reason)}"}}
    end
  end

  @doc false
  def build(run) do
    case started_with_room(run) do
      {:ok, record, run} -> built(run, record)
      {:error, reason, run} -> {:error, {:build, Transitions.describe(reason)}, run}
    end
  end

  defp built(run, record) do
    root = run.world.target_workspace

    with {:ok, record, slotted?} <- Candidate.forwarded(run.plan.mechanism, record),
         {:ok, credential} <- Credentials.fetch(record.id),
         :ok <- Credentials.reachable(credential),
         {:ok, _path} <- Credentials.install(root, credential, host: host(run.world.target)),
         {:ok, serving} <- serving(run, record, slotted?),
         {:ok, _sha} <- Session.fetch_commit(root, run.world.source_workspace, run.plan.commit),
         {:ok, _sha} <- Session.publish_ref(root, @published_ref, run.plan.commit) do
      run
      |> placed(record, credential, serving)
      |> compiled()
    else
      {:error, reason} -> {:error, {:build, Transitions.describe(reason)}}
    end
  end

  defp host(target) do
    case Lagrange.Hosting.Routing.Address.for_environment(target.id) do
      {:ok, hostname} -> hostname
      {:error, _none} -> nil
    end
  end

  defp serving(_run, _record, false), do: {:ok, nil}

  defp serving(run, record, true),
    do: Candidate.adopt(run.plan.mechanism, record, run.world.target_workspace)

  defp placed(run, record, credential, serving) do
    %{
      run
      | record: record,
        sandbox: Slots.sandbox(record),
        credential: credential,
        serving: serving,
        slot: serving && Slots.free(serving)
    }
  end

  @doc """
  The build of a placed run: the commit checked out into the candidate slot,
  its starting build seeded for the tier, then `deps.get` and the compile,
  all in that slot.

  Public so the deployment tests can exercise it directly.
  """
  @spec compiled(map()) :: {:ok, map()} | {:error, {:build, String.t()}}
  def compiled(run) do
    with :ok <- checked_out(run, run.plan.commit),
         :ok <- seeded(run),
         :ok <- from_development(run),
         :ok <- prebuilt(run, run.record),
         :ok <- Schema.step(run.record, "mix deps.get", :build, in_slot(run)),
         :ok <- Probe.compiles(run.record, in_slot(run)),
         :ok <- Schema.step(run.record, @assets_command, :assets, in_slot(run)),
         :ok <- released(run) do
      {:ok, run}
    else
      {:error, reason} -> {:error, {:build, Transitions.describe(reason)}}
    end
  end

  defp released(%{slot: nil}), do: :ok

  defp released(run) do
    release = host_dir(run) |> Path.join("_release")
    File.rm_rf(release)

    case Schema.step(run.record, release_command(), :release, in_slot(run)) do
      :ok ->
        :ok

      {:error, reason} ->
        File.rm_rf(release)

        Logger.warning(
          "deployment #{run.deployment.id} will start from source: " <>
            "its release did not build: #{Transitions.describe(reason)}"
        )

        :ok
    end
  end

  defp release_command do
    "( set -e; export MIX_ENV=prod; " <>
      "HEX_OFFLINE=1 mix deps.get --only prod || mix deps.get --only prod; " <>
      "mix release #{MaterializedApp.release()} --overwrite --path _release )"
  end

  @doc """
  Runs the application's `priv/repo/seeds.exs`, when it has one, against the
  store the run just migrated, so a published site holds the rows its design
  showed. Always `:ok`: a seed that fails is logged and the site serves what
  the store holds.
  """
  @spec store_seeded(map()) :: :ok
  def store_seeded(run) do
    with {:error, reason} <- Schema.step(run.record, @seeds_command, :seed, in_slot(run)) do
      Logger.warning(
        "deployment #{run.deployment.id} serves an unseeded store: #{Transitions.describe(reason)}"
      )
    end

    :ok
  end

  @doc """
  Copies the development workspace's `deps/` and `_build/dev` dependency
  builds into the candidate, without overwriting, when its `mix.lock` equals
  the candidate's (`sandbox/FR-253`). The application's own build and
  `_build/test` stay behind. Always `:ok`: a copy that fails leaves the
  prebuilt set and the compile to fill the gap.
  """
  @spec from_development(map()) :: :ok
  def from_development(run) do
    source = run.world.source_workspace
    target = host_dir(run)

    if same_lock?(source, target) do
      own = own_app(source)

      copies = [
        {Path.join(source, "deps"), Path.join(target, "deps")}
        | for(
            lib <- Path.wildcard(Path.join(source, "_build/dev/lib/*")),
            Path.basename(lib) != own,
            do: {lib, Path.join(target, "_build/dev/lib/" <> Path.basename(lib))}
          )
      ]

      Enum.each(copies, &copy(run, &1))
    end

    :ok
  end

  defp host_dir(%{slot: nil} = run), do: run.world.target_workspace
  defp host_dir(run), do: Path.join(run.world.target_workspace, ".slots/#{run.slot}")

  defp same_lock?(source, target) do
    with {:ok, lock} <- File.read(Path.join(source, "mix.lock")),
         {:ok, ^lock} <- File.read(Path.join(target, "mix.lock")),
         do: true,
         else: (_ -> false)
  end

  defp own_app(source) do
    with {:ok, mix} <- File.read(Path.join(source, "mix.exs")),
         [_, app] <- Regex.run(~r/app:\s*:(\w+)/, mix),
         do: app,
         else: (_ -> nil)
  end

  # The exit status is not read: BSD `cp -n` exits 1 for every file it keeps.
  defp copy(run, {from, into}) do
    with true <- File.dir?(from),
         :ok <- File.mkdir_p(into) do
      System.cmd("cp", ["-an", from <> "/.", into], stderr_to_stdout: true)
    else
      false ->
        :ok

      {:error, reason} ->
        Logger.warning(
          "deployment #{run.deployment.id} could not seed #{into} from development: #{inspect(reason)}"
        )
    end

    :ok
  end

  @doc false
  def in_slot(%{slot: nil}), do: []
  def in_slot(%{slot: slot}), do: [dir: Slots.dir(slot)]

  @doc false
  def checked_out(%{slot: nil}, _sha), do: :ok

  def checked_out(run, sha) do
    with {:ok, _sha} <- Slots.checkout(run.world.target_workspace, run.slot, sha), do: :ok
  end

  defp seeded(%{slot: nil}), do: :ok
  defp seeded(run), do: Candidate.seed(run.record, run.plan.tier, run.serving, run.slot)

  # Every recognised answer starts from the compiled deps (`sandbox/FR-111`).
  # `cp -n` keeps the commit's lock, so `mix deps.get` refetches and the
  # compile rebuilds only the packages whose lock entries differ.
  defp lock_check_script do
    "if [ ! -f mix.lock ]; then echo missing; " <>
      "elif cmp -s mix.lock #{Schema.prewarm_dir()}/mix.lock; then echo match; " <>
      "else echo differs; fi"
  end

  # ⚠️ A lock check that could not be run is a failure, not an answer: the
  # phase that failed is the phase that is named.
  #
  # An answer this does not recognise is still only an answer, and still
  # takes the slow path: the lock is the tenant's, a person cannot see it,
  # and a publish is never refused over one.
  defp prebuilt(run, record) do
    with {:ok, answer} <- lock_check(record, in_slot(run)),
         do: prebuilt(run, record, answer)
  end

  @doc """
  What the target's `mix.lock` says about the prebuilt deps, or why nobody
  could ask.

  Public so `Lagrange.Hosting.Workers.DeploymentWorkerDriftTest` can exercise
  this decision directly.
  """
  @spec lock_check(struct(), keyword()) :: {:ok, String.t()} | {:error, {:lock_check, String.t()}}
  def lock_check(record, opts \\ []) do
    script = "cd #{Keyword.get(opts, :dir, "/workspace")} && " <> lock_check_script()

    case Lagrange.Hosting.execute_in_sandbox(record, {"sh", ["-c", script]}, timeout: 60_000) do
      {:ok, %{exit_status: 0, stdout: stdout}} ->
        {:ok, String.trim(stdout)}

      {:ok, %{exit_status: status, stdout: stdout, stderr: stderr}} ->
        {:error, {:lock_check, "the prebuilt lock check exited #{status}:\n#{stderr}#{stdout}"}}

      {:error, reason} ->
        {:error, {:lock_check, "the prebuilt lock check could not be run: #{inspect(reason)}"}}
    end
  end

  @doc """
  Whether a lock check's answer starts the build from the prebuilt deps.

  `"match"`, `"missing"` and `"differs"` do. An answer nobody recognises
  takes the slow build.
  """
  @spec starts_from_prebuilt?(String.t()) :: boolean()
  def starts_from_prebuilt?(answer), do: answer in ["match", "missing", "differs"]

  defp prebuilt(run, record, answer) do
    if starts_from_prebuilt?(answer),
      do: from_prebuilt(run, record, answer),
      else: cold(run, answer)

    :ok
  end

  defp from_prebuilt(run, record, answer) do
    if answer != "match" do
      Logger.warning(
        "deployment #{run.deployment.id} starts from the prebuilt deps: " <>
          "mix.lock #{lock_answer(answer)}"
      )
    end

    case Schema.prewarm(record, in_slot(run)) do
      :ok ->
        :ok

      {:error, reason} ->
        Logger.warning(
          "deployment #{run.deployment.id} could not start from the prebuilt deps: " <>
            inspect(reason)
        )
    end
  end

  defp cold(run, answer) do
    Logger.warning(
      "deployment #{run.deployment.id} builds without the prebuilt deps: " <>
        "mix.lock #{lock_answer(answer)}"
    )
  end

  defp lock_answer("missing"), do: "is missing from the commit"
  defp lock_answer("differs"), do: "differs from the prebuilt lock"
  defp lock_answer(other), do: "could not be compared: #{other}"

  @doc """
  The target's started sandbox, waiting in `:awaiting_capacity` while the host
  has no room, until `:deploy_capacity_wait_ms` passes or the deployment is
  cancelled (`sandbox/FR-321`). Answers the run with its deployment as read last.
  """
  @spec started_with_room(map()) :: {:ok, struct(), map()} | {:error, term(), map()}
  def started_with_room(run) do
    config = Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Publish, [])
    wait_ms = Keyword.get(config, :deploy_capacity_wait_ms, :timer.minutes(30))
    recheck_ms = Keyword.get(config, :deploy_capacity_recheck_ms, :timer.seconds(30))

    start =
      Lagrange.Resource.Binding.lookup({__MODULE__, :started_sandbox}) ||
        fn target -> started_sandbox(target, deployment: run.deployment, wait_ms: 0) end

    deadline = System.monotonic_time(:millisecond) + wait_ms - waited_ms(run.deployment)

    case as_unavailable(start.(run.world.target)) do
      {:error, {:sandbox_unavailable, :no_capacity}} ->
        case waiting(run) do
          %{state: :awaiting_capacity} = waiting ->
            awaited(%{run | deployment: waiting}, start, deadline, recheck_ms)

          _ended ->
            {:error, {:sandbox_unavailable, :no_capacity}, run}
        end

      {:ok, record} when run.deployment.state == :awaiting_capacity ->
        retried(run, {:ok, record}, start, deadline, recheck_ms)

      {:ok, record} ->
        {:ok, record, run}

      {:error, reason} ->
        {:error, reason, run}
    end
  end

  defp waiting(%{deployment: %{state: :awaiting_capacity} = deployment}), do: deployment
  defp waiting(run), do: Transitions.transition(run.deployment, run.world, :awaiting_capacity)

  defp waited_ms(%{state: :awaiting_capacity, phase_times: %{"awaiting_capacity" => since}}) do
    case DateTime.from_iso8601(since) do
      {:ok, since, _offset} -> max(DateTime.diff(DateTime.utc_now(), since, :millisecond), 0)
      _unreadable -> 0
    end
  end

  defp waited_ms(_deployment), do: 0

  defp awaited(run, start, deadline, recheck_ms) do
    remaining = deadline - System.monotonic_time(:millisecond)

    if remaining <= 0 do
      {:error, {:sandbox_unavailable, :no_capacity}, run}
    else
      Process.sleep(min(recheck_ms, remaining))
      run = reread(run)

      if run.deployment.state == :awaiting_capacity do
        retried(run, as_unavailable(start.(run.world.target)), start, deadline, recheck_ms)
      else
        {:error, run.deployment.state, run}
      end
    end
  end

  defp reread(run),
    do: %{run | deployment: Ash.get!(Deployment, run.deployment.id, actor: run.world.actor)}

  defp as_unavailable({:error, :no_capacity}), do: {:error, {:sandbox_unavailable, :no_capacity}}
  defp as_unavailable(result), do: result

  defp retried(run, {:error, {:sandbox_unavailable, :no_capacity}}, start, deadline, recheck_ms),
    do: awaited(run, start, deadline, recheck_ms)

  defp retried(run, {:ok, record}, _start, _deadline, _recheck_ms) do
    case Transitions.transition(run.deployment, run.world, :building) do
      {:ok, building} -> {:ok, record, %{run | deployment: building}}
      {:error, {_name, output}} -> {:error, output, reread(run)}
    end
  end

  defp retried(run, {:error, reason}, _start, _deadline, _recheck_ms), do: {:error, reason, run}

  @doc false
  def bind_start(start) when is_function(start, 1) do
    Process.put({__MODULE__, :started_sandbox}, start)
    :ok
  end

  # ⚠️ A sandbox that is not running is started rather than refused.
  #
  # ⚠️ "Not running" is the mechanism's answer, never the column's:
  # `repair_sandbox/2` asks and repairs only what it names.
  @doc """
  The target's sandbox, made usable before anything is run in it.

  Short of room on the host, it waits for room up to the admission wait, as a
  start does, rather than failing the build (`sandbox/FR-324`); placing stops
  idle sandboxes first (`sandbox/FR-325`), and a sandbox left `starting` is
  started by its capacity wait. While it waits, `opts[:deployment]` reads
  `waiting_since` and `wait_detail`, cleared when the wait ends. `opts[:wait_ms]`
  replaces the admission wait; the build phase passes 0 and waits in
  `:awaiting_capacity` instead (`sandbox/FR-321`).

  Public so `Lagrange.Hosting.Workers.DeploymentWorkerDriftTest` can exercise
  this decision directly.
  """
  @spec started_sandbox(struct(), keyword()) :: {:ok, struct()} | {:error, term()}
  def started_sandbox(target, opts \\ []) do
    wait_ms = Keyword.get_lazy(opts, :wait_ms, &Placements.admission_wait_ms/0)
    deadline = System.monotonic_time(:millisecond) + wait_ms
    wait_for_room(target, opts[:deployment], deadline, 500, nil)
  end

  # `waiting` is nil until the build waits, then the record left `starting`,
  # or `:provision` for a sandbox not yet placed.
  defp wait_for_room(target, deployment, deadline, backoff_ms, waiting) do
    result = attempt_start(target, waiting)

    case {no_room(result, waiting), System.monotonic_time(:millisecond) < deadline} do
      {nil, _} ->
        mark_wait(deployment, waiting, nil)
        result

      {_still, false} ->
        mark_wait(deployment, waiting, nil)
        {:error, :no_capacity}

      {still, true} ->
        deployment =
          if is_nil(waiting),
            do: mark_wait(deployment, nil, "waiting for room on the host"),
            else: deployment

        Process.sleep(backoff_ms)
        wait_for_room(target, deployment, deadline, min(backoff_ms * 2, 10_000), still)
    end
  end

  defp attempt_start(_target, %SandboxRecord{id: id}),
    do: Ash.get(SandboxRecord, id, authorize?: false)

  defp attempt_start(target, _waiting) do
    with {:ok, record, _provisioned?} <- Hosting.ensure_sandbox_for_environment(target) do
      Hosting.repair_sandbox(record)
    end
  end

  defp no_room({:ok, %SandboxRecord{state: :starting} = record}, waiting) do
    if is_struct(waiting, SandboxRecord) or AwaitCapacity.waiting?(record.id), do: record
  end

  defp no_room({:error, {:sandbox_unavailable, :no_capacity}}, _waiting), do: :provision
  defp no_room({:error, :no_capacity}, _waiting), do: :provision
  defp no_room(_result, _waiting), do: nil

  defp mark_wait(nil, _waiting, _detail), do: nil
  defp mark_wait(deployment, nil, nil), do: deployment

  defp mark_wait(deployment, _waiting, detail) do
    deployment
    |> Ash.Changeset.for_update(
      :wait_for_room,
      %{waiting_since: detail && DateTime.utc_now(), wait_detail: detail},
      authorize?: false
    )
    |> Ash.update()
    |> case do
      {:ok, updated} -> updated
      {:error, _reason} -> deployment
    end
  end

  # Apply: the tier the classifier chose, and nothing above it.
  @doc """
  The apply phase of one run. Public so the deployment tests
  can exercise it directly.
  """
  @spec apply_tier(map()) :: {:ok, map()} | {:error, {:apply, String.t()}}
  def apply_tier(run) do
    case tier_action(run) do
      :ok -> {:ok, run}
      {:error, reason} -> {:error, {:apply, Transitions.describe(reason)}}
    end
  end

  # Reload tier. `:c.lm/0` reloads every module whose beam on disk is newer,
  # which is why the classifier's mechanism floor is read off `call/5`.
  #
  # ⚠️ A reload assumes a running server; a target with none would smoke-test
  # for three minutes against a port nothing listens on.
  #
  # Every tier, in a slotted sandbox: the candidate starts in its own slot and
  # the serving one is not touched.
  defp tier_action(%{slot: slot} = run) when is_binary(slot) do
    with :ok <- MaterializedApp.stop(run.record, slot),
         do: MaterializedApp.start(run.record, slot)
  end

  defp tier_action(%{plan: %{tier: :reload}} = run) do
    with :ok <- Schema.step(run.record, "mix compile", :apply, []),
         {:ok, _reloaded} <- run.plan.mechanism.call(run.sandbox, :c, :lm, [], 60_000) do
      MaterializedApp.ensure_started(run.record)
    end
  end

  # Restart tier. The node goes away and comes back on the new code. The
  # workspace is the same one, so nothing is transferred a second time.
  defp tier_action(%{plan: %{tier: :restart}} = run),
    do: MaterializedApp.restart(run.record)

  # Replace tier. The sandbox's compute is replaced on the same record, the
  # rebuild `repair_sandbox/2` takes. The workspace is environment-scoped,
  # so the new compute comes up on the tree this deployment published.
  #
  # ⚠️ Compute only, never `Hosting.destroy_sandbox/1`: a destroy drops the
  # environment's database and releases its custom domains.
  defp tier_action(%{plan: %{tier: :replace}} = run) do
    withhold_route(run)

    with {:ok, _started} <- replace_compute(run.record), do: :ok
  end

  # `start_sandbox/1` starts the application too
  # (`MaterializedApp.ensure_started/1`); a second start would not bind.
  defp replace_compute(record) do
    AdvisoryLock.with_sandbox(record.id, fn ->
      with {:ok, rebuilt} <- Recompute.rebuild_compute(record),
           do: Hosting.start_sandbox(rebuilt)
    end)
  end

  @doc """
  Puts the previous artifact back into a sandbox whose in-place replacement
  failed: its commit published into the workspace, built, the compute rebuilt
  on it and asked to answer (`routing/FR-033/S3`). A first publish has nothing
  to put back.
  """
  @spec restore_in_place(map()) :: :ok | {:error, String.t()}
  def restore_in_place(%{plan: %{previous: nil}}), do: :ok

  def restore_in_place(run) do
    root = run.world.target_workspace
    commit = run.plan.previous.source_commit_sha

    with {:ok, record} <- Hosting.get_sandbox(run.record.id, authorize?: false),
         {:ok, _sha} <- Session.publish_ref(root, @published_ref, commit),
         :ok <- Schema.step(record, "mix deps.get", :rollback, []),
         :ok <- Probe.compiles(record, []),
         :ok <- Schema.step(record, @assets_command, :rollback, []),
         {:ok, started} <- replace_compute(record),
         :ok <- served(started.address) do
      :ok
    else
      {:error, reason} ->
        {:error, "the previous version could not be put back: #{Transitions.describe(reason)}"}
    end
  end

  # ⚠️ Before the rebuild, so the new compute is never routed while unproven
  # (`routing/FR-033/S2`). A failed mark is logged, never a failed publish.
  defp withhold_route(run) do
    case Ash.update(run.deployment, %{}, action: :mark_in_place, actor: run.world.actor) do
      {:ok, _marked} ->
        :ok

      {:error, reason} ->
        Logger.warning(
          "deployment #{run.deployment.id}: the in-place replacement could not be " <>
            "marked, so its route is not withheld: #{inspect(reason)}"
        )
    end
  end

  # Smoke: the platform's one definition of "serving", asked of the
  # deployment rather than of a generation.
  # The candidate's own port, never the recorded address: that is the
  # version still serving, and asking it would pass a candidate that never
  # started.
  @doc """
  The smoke phase of one run. Public so the deployment tests
  can exercise it directly.
  """
  @spec smoke(map()) :: {:ok, map()} | {:error, {:smoke, String.t()}}
  def smoke(%{slot: slot} = run) when is_binary(slot) do
    with {:ok, address} <- Candidate.address(run.plan.mechanism, run.record, slot),
         :ok <- served(address) do
      {:ok, %{run | address: address}}
    else
      {:error, reason} -> {:error, {:smoke, Transitions.describe(reason)}}
    end
  end

  def smoke(run) do
    case Hosting.sandbox_for_environment(run.world.target.id) do
      {:ok, record} ->
        case served(record.address) do
          :ok -> {:ok, %{run | record: record}}
          {:error, reason} -> {:error, {:smoke, Transitions.describe(reason)}}
        end

      {:error, reason} ->
        {:error, {:smoke, Transitions.describe(reason)}}
    end
  end

  defp served(address) do
    with :ok <- Probe.serves(address, @smoke_routes, []),
         do: Probe.links_served(address, hd(@smoke_routes))
  end
end
