defmodule Lagrange.Hosting.Interface do
  @moduledoc """
  The implementations behind `Lagrange.Hosting`'s lifecycle interface
  (contracts/mechanism.md §Domain code interface).

  ## Why these are here rather than in the domain

  `Lagrange.Hosting` is an `Ash.Domain`, and its `resources` block declares code
  interfaces for *resource actions*. The lifecycle calls are sagas spanning
  several resources plus a mechanism, so they are ordinary functions delegated
  to from the domain — which keeps the domain the single place a caller looks
  without pretending a multi-resource saga is a resource action.

  Callers use `Lagrange.Hosting`, never this module directly.
  """

  require Ash.Query

  @doc """
  Provisions a sandbox for an environment. Idempotent per environment.

  Accepts either an `Lagrange.Hosting.Environment` record or the plain
  environment-shaped map `Lagrange.Hosting.Provision` has always taken.

  ## ⚠️ The record clause reads the owner off the project

  `Lagrange.Hosting.Provision`'s first step does `Map.fetch!(environment,
  :owner_ref)`, and **`Lagrange.Hosting.Environment` has no `owner_ref`**: the
  owner is on its project. The record clause adds it, so this domain's own
  environment resource can be passed to its own provisioning entry point.

  ⚠️ **The resource limits stay `nil`, and that is `003`'s open question rather
  than a value chosen here.** `Environment` records `target_stack`,
  `template_name`, `availability_mode` and a network allowlist; it records no
  CPU, memory or disk limit at all. `SandboxRecord` accepts `nil` for each, so a
  sandbox provisioned from an environment is provisioned without them -- which
  is the same *unset means unrestricted* reading that
  `AshSandbox.EnvironmentTemplate` refuses by name for `network_allowlist`.
  It stays unset rather than papered over with a default that would then be the
  number nobody chose.
  """
  @spec provision_sandbox(map() | struct(), keyword()) :: {:ok, struct()} | {:error, term()}
  def provision_sandbox(environment, opts \\ [])

  def provision_sandbox(%Lagrange.Hosting.Environment{} = environment, opts) do
    case Ash.get(Lagrange.Hosting.Project, environment.project_id, authorize?: false) do
      {:ok, project} ->
        environment
        |> Map.from_struct()
        |> Map.put(:owner_ref, project.owner_ref)
        |> Lagrange.Hosting.Provision.run(opts)

      {:error, _reason} ->
        {:error, {:project_not_found, environment.project_id}}
    end
  end

  def provision_sandbox(environment, opts) do
    Lagrange.Hosting.Provision.run(environment, opts)
  end

  @doc "Looks up the sandbox belonging to an environment."
  @spec sandbox_for_environment(String.t(), keyword()) :: {:ok, struct()} | {:error, term()}
  def sandbox_for_environment(environment_ref, opts \\ []) do
    Lagrange.Hosting.SandboxRecord
    |> Ash.Query.filter(environment_ref == ^to_string(environment_ref))
    |> Ash.Query.limit(1)
    |> Ash.read(Keyword.put_new(opts, :authorize?, false))
    |> case do
      {:ok, [record]} -> {:ok, record}
      {:ok, []} -> {:error, :not_found}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  The environment's sandbox, provisioning one only if it has none.

  Answers `{:ok, sandbox, provisioned?}`, where the flag says whether *this*
  call is the reason the sandbox exists. Callers that need to distinguish a
  state transition from a no-op read it; callers that only need a sandbox
  ignore it.

  ## Why it lives here rather than at either caller

  This is the pair above it -- `sandbox_for_environment/2` then
  `provision_sandbox/2` -- composed in the one order that respects
  the rule **there is one sandbox per environment**, so the lookup comes
  first and provisioning is what happens when the lookup finds nothing. Written
  the other way round, or written twice, it is the branch that drifts.

  ⚠️ **Both failure paths answer `{:sandbox_unavailable, reason}`,
  deliberately.** A lookup that errors for a reason other than `:not_found` has
  not established that the environment has no sandbox -- it has established
  that the question could not be answered -- and reporting that as
  `:not_found` would provision a second sandbox for an environment that may
  already have one. Provisioning failing and asking failing are the same
  condition to a caller: *no sandbox is available and it is not because none
  was wanted*.

  ⚠️ **The lookup is unauthorized by default**, as `sandbox_for_environment/2`
  is. A sandbox record carries no `owner_ref` of its own, so any organization
  check belongs on the **environment**, before this is called.
  """
  @spec ensure_sandbox_for_environment(map() | struct(), keyword()) ::
          {:ok, struct(), boolean()} | {:error, {:sandbox_unavailable, term()}}
  def ensure_sandbox_for_environment(environment, opts \\ []) do
    case sandbox_for_environment(environment.id, opts) do
      {:ok, sandbox} ->
        {:ok, sandbox, false}

      {:error, :not_found} ->
        case provision_sandbox(environment, opts) do
          {:ok, sandbox} -> {:ok, sandbox, true}
          {:error, reason} -> {:error, {:sandbox_unavailable, reason}}
        end

      {:error, reason} ->
        {:error, {:sandbox_unavailable, reason}}
    end
  end

  @doc "Reconciles recorded state against what mechanisms actually report (FR-015)."
  @spec reconcile_sandboxes(keyword()) :: {:ok, map()} | {:error, term()}
  def reconcile_sandboxes(opts \\ []) do
    Lagrange.Hosting.Reconcile.reconcile_sandboxes(opts)
  end

  @doc """
  The sandbox's live state, as its mechanism reports it right now.

  Returns `ExSandbox.Mechanism.status/1`'s value verbatim --
  `{:ok, ExSandbox.Mechanism.status()} | {:error, term()}` -- with no
  collapsing of `:absent` into `:stopped`, or `:unknown` into either. This is
  genuinely new code: no existing call site surfaces `status/1` as
  platform-facing data today, only as an internal decision input inside
  `Lagrange.Hosting.Lifecycle`, `Lagrange.Hosting.Reconcile`, and `ex_sandbox`'s own
  conformance suite.

  `opts` is accepted for parity with `sandbox_for_environment/2`'s own
  shape; nothing reads it -- there is no Ash
  query here to hand it to, since a mechanism's `status/1` is a plain
  function call, not a resource action.
  """
  @spec sandbox_status(struct(), keyword()) ::
          {:ok, ExSandbox.Mechanism.status()} | {:error, term()}
  def sandbox_status(sandbox_record, opts \\ [])

  def sandbox_status(%{mechanism: nil} = sandbox_record, _opts),
    do: {:error, {:no_mechanism_recorded, sandbox_record.id}}

  def sandbox_status(%{mechanism: stack} = sandbox_record, _opts) do
    with {:ok, mechanism} <- Lagrange.Hosting.Registry.fetch(stack) do
      ExSandbox.status(mechanism, Lagrange.Hosting.SandboxRecord.to_sandbox(sandbox_record))
    end
  end

  @doc """
  An environment's sandbox state in one call: `sandbox_for_environment/2` and
  then `sandbox_status/2`, with both failure paths given the answer a surface
  can display.

  `:absent` when the environment has never had a sandbox provisioned. Distinct
  in *cause* from `sandbox_status/2` itself reporting `:absent` -- a mechanism
  that provisioned one and then lost track of it -- but displayed identically,
  "definitely not there" either way.

  `:unknown` when a sandbox row exists and the mechanism could not answer for
  it. Never conflated with `:absent`: one says the sandbox is not there, the
  other says nobody knows, and `Lagrange.Hosting.StatusWatcher.Cadence` re-reads
  them for different reasons.

  Neither call raises -- every path in both returns an error tuple, which is
  what makes this `case`-of-`case` reducible to three outcomes.

  ## ⚠️ Reading a state never provisions one

  And `studio/FR-002/S1` is its regression test. Nothing here calls
  `ensure_sandbox_for_environment/2`: an environment with no sandbox reports
  `:absent` forever, and the sandbox arrives when a person asks for it on a
  surface built to ask.

  `:waiting_for_capacity` while a start waits for a gateway with room
  (`sandbox/FR-279/S2`).
  """
  @spec environment_sandbox_state(String.t()) ::
          ExSandbox.Mechanism.status() | :absent | :waiting_for_capacity
  def environment_sandbox_state(environment_id) do
    case sandbox_for_environment(environment_id) do
      {:ok, %{state: :starting} = sandbox_record} ->
        if Lagrange.Hosting.Beam.Placements.waiting?(sandbox_record.id),
          do: :waiting_for_capacity,
          else: reported(sandbox_record)

      {:ok, sandbox_record} ->
        reported(sandbox_record)

      {:error, _reason} ->
        :absent
    end
  end

  @doc """
  Both answers about an environment's sandbox: what the registry believes, and
  what the mechanism reports.

  `environment_sandbox_state/1` is this with the first half thrown away, which
  is right for a surface that only displays a state. The cold-start path needs
  both, because the two together are the only way to tell the drift this change
  repairs from a sandbox the platform deliberately made unavailable: a row
  reading `:running` over compute the mechanism reports `:stopped` is
  infrastructure that went away underneath us, and a row reading `:stopped` is
  somebody's decision.

  `recorded` is `nil` for an environment that has never had a sandbox. That
  case reports `:absent` too, and nothing may repair it -- there is no compute
  to rebuild and a request must never provision one.
  """
  @spec environment_sandbox_drift(String.t()) :: %{
          recorded: atom() | nil,
          reported: ExSandbox.Mechanism.status() | :absent,
          failure_reason: atom() | nil
        }
  def environment_sandbox_drift(environment_id) do
    case sandbox_for_environment(environment_id) do
      {:ok, sandbox_record} ->
        %{
          recorded: sandbox_record.state,
          reported: reported(sandbox_record),
          failure_reason: sandbox_record.failure_reason
        }

      {:error, _reason} ->
        %{recorded: nil, reported: :absent, failure_reason: nil}
    end
  end

  defp reported(sandbox_record) do
    case sandbox_status(sandbox_record) do
      {:ok, state} -> state
      {:error, _reason} -> :unknown
    end
  end

  @doc """
  Where an environment's sandbox can be reached from this host, or `nil`.

  Takes the live state the caller already read rather than reading it again:
  every caller of this needs both halves, and a second
  `ExSandbox.Mechanism.status/1` call per render is the per-viewer traffic this
  cycle exists to remove.

  ## The registry's recorded address, and only for a running sandbox

  `Lagrange.Hosting.Lifecycle` writes back whatever `start/1` returned as part of
  the same transition that records `:running`, and `mark_stopped` clears it
  (`003-FR-022`) -- so the recorded value was true at the transition that
  recorded it, and a non-running row has none to give.

  Asking the mechanism instead would be a daemon round-trip on a read a surface
  makes. The cost of the recorded answer is a sandbox whose container was recreated underneath the
  platform: its published port moved and the record still names the old one.
  `Lagrange.Hosting.Reconcile` is what detects that, on the schedule the host
  gives it, rather than every reader paying for it.

  A missing address on a running sandbox is `nil`, not an error. A mechanism
  that offers no reachability at all -- `ExSandbox.Mechanism.Beam`, which has
  only an opaque `"peer:<id>"` handle -- is an ordinary case, and a caller that
  had to rescue to render it would eventually render something else instead.
  """
  @spec environment_sandbox_address(String.t(), ExSandbox.Mechanism.status() | :absent) ::
          String.t() | nil
  def environment_sandbox_address(environment_id, :running) do
    case sandbox_for_environment(environment_id) do
      {:ok, %{address: address}} when is_binary(address) -> address
      _no_address -> nil
    end
  end

  def environment_sandbox_address(_environment_id, _state), do: nil

  @doc """
  What the environment's materialized application says about its own last
  compile and how far its build has come (`MaterializedApp.reading/1`), or
  `nil` when there is no such application to ask.

  Takes the live state for the same reason `environment_sandbox_address/2`
  does, and answers `nil` for every state but `:running`: a sandbox that is not
  running has no process whose output could be read, and reporting `:unknown`
  there would put a "nobody knows" disclosure on a surface that already says,
  correctly, that the sandbox is not up.

  ## ⚠️ `nil` while nothing is built

  A workspace with no `mix.exs` answers `nil` -- *not applicable* -- because
  `:unknown` would disclose uncertainty about something that was never there.
  """
  @spec environment_sandbox_build_reading(String.t(), ExSandbox.Mechanism.status() | :absent) ::
          {Lagrange.Hosting.MaterializedApp.t(),
           Lagrange.Hosting.MaterializedApp.progress() | nil}
          | nil
  def environment_sandbox_build_reading(environment_id, :running) do
    with {:ok, %{mechanism: stack} = record} when not is_nil(stack) <-
           sandbox_for_environment(environment_id),
         {:ok, _mechanism} <- Lagrange.Hosting.Registry.fetch(stack) do
      Lagrange.Hosting.MaterializedApp.reading(record)
    else
      _no_application -> nil
    end
  end

  def environment_sandbox_build_reading(_environment_id, _state), do: nil

  @doc """
  Makes a sandbox usable, or says why it cannot be, without trusting the row.

  `hosting_records.state` is a belief written the last time the platform acted;
  `ExSandbox.Mechanism.status/1` is what the compute reports right now. When the
  two disagree — a host that rebooted, a container the daemon pruned, an
  operator's `docker rm` — every exec and every visitor request fails against a
  row that still says `running`. This reads the fact and takes the one rung the
  fact selects:

  | reported status | rung |
  | --- | --- |
  | `:running` | none; a record not yet saying so is marked running at the mechanism's address |
  | `:starting`, `:stopping` | none; it is there |
  | `:stopped`, `:provisioned` | start it |
  | `:absent` | rebuild its compute, then start it |
  | `:unknown` | none; `{:error, {:sandbox_unresponsive, :unknown}}` |
  | `{:error, reason}` | none; `{:error, {:mechanism_unreachable, reason}}` |

  ## ⚠️ It is a lookup, not an escalation

  Nothing here tries a rung and falls back to the next one. Try-then-fall-back
  is Docker-shaped thinking: `ExSandbox.Mechanism.Beam.start/1` answers
  `{:error, :mechanism_error}` for anything it has not explicitly marked
  stopped, so a ladder that started first and rebuilt on failure would rebuild
  a healthy BEAM sandbox. The status names the rung; there is no second attempt.

  ## ⚠️ `:unknown` is a refusal, and deliberately so

  A sandbox whose process the kernel OOM-killed reports `:unknown`, and reports
  it again after every restart. Healing it turns a tenant's memory bug into a
  restart loop that looks like flakiness, and the tenant never learns what is
  wrong. `:unknown` is reported to the caller and left alone.

  The two error tags stay distinct for the same reason
  `environment_sandbox_state/1` is the wrong function to reach for here: it
  collapses `{:error, _}` into `:unknown`, which is right for a status display
  and wrong for a decision. One says the sandbox is not answering; the other
  says the platform could not ask.
  """
  @spec repair_sandbox(struct(), keyword()) :: {:ok, struct()} | {:error, term()}
  def repair_sandbox(record, opts \\ []) do
    with {:ok, _rung, record} <- repair(record, opts), do: {:ok, record}
  end

  # The same ladder, answering *which* rung it took as well as the record.
  # `execute_in_sandbox/3` needs the distinction and cannot recover it from the
  # record: a repair that started a sandbox and a no-op both hand back
  # something shaped like a sandbox record.
  @spec repair(struct(), keyword()) ::
          {:ok, :none | :started | :rebuilt, struct()} | {:error, term()}
  defp repair(record, opts) do
    case sandbox_status(record, opts) do
      {:ok, :running} ->
        if registered?(record), do: {:ok, :none, record}, else: adopt(record)

      {:ok, status} when status in [:starting, :stopping] ->
        {:ok, :none, record}

      {:ok, status} when status in [:stopped, :provisioned, :absent] ->
        # Serialized per sandbox, and the status re-read inside the lock rather
        # than reused from above. `Lagrange.Hosting.Lifecycle` has no transition
        # guard, so two callers arriving on one drifted record would both climb
        # the `:absent` rung and run destroy-then-provision twice over it — the
        # one step here that is not idempotent. The loser re-reads, finds
        # `:running`, and takes the no-op rung.
        Lagrange.Hosting.AdvisoryLock.with_sandbox(record.id, fn ->
          case sandbox_status(record, opts) do
            {:ok, again} when again in [:running, :starting, :stopping] ->
              {:ok, :none, record}

            {:ok, :absent} ->
              with {:ok, rebuilt} <- Lagrange.Hosting.Recompute.rebuild_compute(record),
                   {:ok, started} <- start(rebuilt, :absent, opts),
                   do: {:ok, :rebuilt, started}

            {:ok, again} when again in [:stopped, :provisioned] ->
              with {:ok, started} <- start(record, again, opts), do: {:ok, :started, started}

            {:ok, :unknown} ->
              decline(record, :unknown)

            {:error, reason} ->
              decline(record, {:error, reason})
          end
        end)

      {:ok, :unknown} ->
        decline(record, :unknown)

      {:error, reason} ->
        decline(record, {:error, reason})
    end
  end

  # The rung is carried into the operation record rather than inferred from it
  # A record saying only "this sandbox was started" reads
  # the same whether the platform woke an idle sandbox on purpose or repaired
  # one the infrastructure took away, and the second is the one an operator has
  # to be able to count.
  defp start(record, reported, opts) do
    Lagrange.Hosting.Lifecycle.start_sandbox(
      record,
      Keyword.put(
        opts,
        :operation_detail,
        "repair: the mechanism reported #{reported} for a record in #{record.state}"
      )
    )
  end

  # A repair the platform refused to attempt. Nothing ran, so
  # `Lagrange.Hosting.Lifecycle` never writes a record for it; without this one
  # the refusal would repeat forever without anyone seeing it.
  #
  # ⚠️ `failure_reason` tells this apart from a repair attempted and failed
  # (`:mechanism_error`, via `Provision.classify/1`), so the two refusals differ.
  #
  # `:resource_cap` is the sandbox declining to answer for the tenant's reasons
  # (an OOM-killed process reports `:unknown`); `:host_unreachable` is the
  # platform unable to ask at all.
  defp registered?(%{state: :running, address: address}), do: address not in [nil, ""]
  defp registered?(_record), do: false

  defp adopt(record) do
    Lagrange.Hosting.AdvisoryLock.with_sandbox(record.id, fn ->
      case Lagrange.Hosting.Lifecycle.adopt_running(record) do
        {:ok, adopted} ->
          {:ok, :none, adopted}

        {:error, reason} ->
          require Logger

          Logger.warning(
            "sandbox #{record.id}: running but recorded #{record.state} with no usable " <>
              "address, and adopting it failed: #{inspect(reason)}"
          )

          {:ok, :none, record}
      end
    end)
  end

  defp decline(record, :unknown) do
    record
    |> write_declined_repair(:resource_cap, "repair declined: the mechanism reported unknown")
    |> then(fn :ok -> {:error, {:sandbox_unresponsive, :unknown}} end)
  end

  defp decline(record, {:error, reason}) do
    record
    |> write_declined_repair(
      :host_unreachable,
      "repair declined: the mechanism could not be asked (#{inspect(reason)})"
    )
    |> then(fn :ok -> {:error, {:mechanism_unreachable, reason}} end)
  end

  defp write_declined_repair(record, cause, detail) do
    Lagrange.Hosting.OperationLog.record(
      :start,
      %{
        owner_ref: record.owner_ref,
        environment_ref: record.environment_ref,
        sandbox_ref: record.id,
        duration_ms: 0,
        occurred_at: DateTime.utc_now()
      },
      {:error, :repair_declined},
      fn _declined -> {cause, detail} end
    )
  end

  # `repair: false` is for the one kind of caller that must not heal: a *read*
  # taken on a schedule. `Lagrange.Hosting.MaterializedApp.build_state/1` is the
  # only one, and its own comment says why. Everything else is a point of use,
  # and a point of use repairs.
  defp maybe_repair(record, false, _opts), do: {:ok, :none, record}
  defp maybe_repair(record, true, opts), do: repair(record, opts)

  @doc """
  Runs a command in a sandbox, repairing the sandbox at most once around it.

  The repair happens **before** the command, because a command run against
  compute that is not there is a failure the tenant sees rather than a signal
  the platform can use. It happens **again**, at most once, when the command
  fails and the status has changed since the first read: a sandbox the idle
  sweep stopped between the two calls is that race.

  ## ⚠️ The status decides whether to repair. The error never does.

  It is tempting to read the failure and retry on the ones that sound like a
  missing sandbox. `ExSandbox.Mechanism.Beam` returns
  `{:could_not_run, {:timeout, _}}` for a tenant's own command that outran its
  timeout (`beam.ex:1257`) and `{:could_not_run, :unknown_sandbox}` for a
  sandbox that is genuinely gone (`beam.ex:1202`) — the same tag for opposite
  causes, and the Docker mechanism's strings are worse. A platform that repaired
  on the tag would restart a sandbox because a tenant's test suite is slow.

  So a failure is only ever a reason to *ask the mechanism again*. If the
  mechanism still reports the sandbox running, the failure is the command's own
  and is returned exactly as it came back, including a non-zero exit status
  from a command that ran perfectly well.
  """
  @spec execute_in_sandbox(struct(), {String.t(), [String.t()]}, keyword()) ::
          {:ok, map()} | {:error, term()}
  def execute_in_sandbox(record, {_cmd, _args} = command, opts \\ []) do
    {exec_opts, repair_opts} = Keyword.split(opts, [:timeout, :env, :cwd, :user, :stdin])
    {repair?, repair_opts} = Keyword.pop(repair_opts, :repair, true)

    with {:ok, _rung, record} <- maybe_repair(record, repair?, repair_opts) do
      case execute(record, command, exec_opts) do
        {:ok, completion} ->
          {:ok, completion}

        {:error, reason} ->
          # ⚠️ The failure is a reason to *ask the mechanism again*, never to act.
          # `{:could_not_run, _}` covers both a slow tenant command and a gone
          # sandbox, so never retry on the tag without the second status read.
          case maybe_repair(record, repair?, repair_opts) do
            # Nothing was repaired: the mechanism still reports the sandbox
            # usable, so the failure belongs to the command and is returned as
            # it came back.
            {:ok, :none, _record} -> {:error, reason}
            {:ok, _rung, repaired} -> execute(repaired, command, exec_opts)
            # A repair that itself failed says nothing the caller did not
            # already learn from the command; the command's own error is the
            # one that names what it was trying to do.
            {:error, _repair_failed} -> {:error, reason}
          end
      end
    end
  end

  defp execute(record, command, opts) do
    with {:ok, mechanism} <- Lagrange.Hosting.Registry.fetch(record.mechanism) do
      ExSandbox.execute(
        mechanism,
        Lagrange.Hosting.SandboxRecord.to_sandbox(record),
        command,
        opts
      )
    end
  end
end
