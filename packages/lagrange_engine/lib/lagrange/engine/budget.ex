defmodule Lagrange.Engine.Budget do
  @moduledoc """
  A run held to its budget (`agents/FR-424`, `agents/FR-425`,
  `metering/FR-034`, `metering/FR-037`).

  Every model call reserves its ceiling against the run's budget before it
  launches and settles to what it cost after. A call whose reservation does
  not fit, or that the harness stopped at its ceiling, parks the run on a
  `:budget_reached` gate on its own stage; a lift raises the budget, records
  who allowed it, and resumes that stage's session. An unpaid tenant past
  its period's allowance parks the same way, with the hard limit named, and
  only a plan change or the renewal lifts it.
  """
  @moduledoc tier: :public

  require Ash.Query
  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Meter
  alias Lagrange.Engine.Pause
  alias Lagrange.Engine.Profiles.Resolved
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model.Estimate
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.TenantAdmission

  @kind :budget_reached
  @lifters [:person, :operator, :upgrade, :renewal, :purchase]

  @type limit :: :run_budget | :plan_allowance

  @doc """
  Reserves `amount` of `run`'s budget for one call on `stage`. Atomic: of
  concurrent reservations, only those that fit together succeed. A refused
  one answers `{:parked, :run_budget}` and writes nothing.
  """
  @spec reserve(Run.t(), Stage.t(), Decimal.t()) ::
          {:ok, Run.t()} | {:parked, limit()} | {:error, term()}
  def reserve(%Run{} = run, %Stage{} = stage, %Decimal{} = amount) do
    [Run, Stage]
    |> Ash.transact(fn ->
      with {:ok, run} <- Engine.reserve_spend(run, stage.id, amount, authorize?: false),
           {:ok, _stage} <- Engine.hold_reservation(stage, amount, authorize?: false) do
        {:ok, run}
      end
    end)
    |> case do
      {:ok, {:ok, run}} -> {:ok, run}
      {:ok, run} when is_struct(run, Run) -> {:ok, run}
      {:error, error} -> if stale?(error), do: {:parked, :run_budget}, else: {:error, error}
    end
  end

  @doc """
  Settles a call on `stage`: releases its `reserved` amount from the run and
  the stage, and adds `actual`, what it cost. A ledger that prices the run
  higher than its settled calls raises the spend to the ledger's figure.
  """
  @spec settle(Run.t(), Stage.t(), Decimal.t(), Decimal.t()) :: {:ok, Run.t()} | {:error, term()}
  def settle(%Run{} = run, %Stage{} = stage, %Decimal{} = reserved, %Decimal{} = actual) do
    [Run, Stage]
    |> Ash.transact(fn ->
      with {:ok, _stage} <- Engine.release_reservation(stage, reserved, authorize?: false) do
        settle_run(run.id, stage.id, reserved, actual)
      end
    end)
    |> case do
      {:ok, {:ok, run}} -> {:ok, run}
      {:ok, run} when is_struct(run, Run) -> {:ok, run}
      {:error, error} -> {:error, error}
    end
  end

  @doc """
  The run half of `settle/4`, for a caller already writing the stage in its
  own transaction (`Lagrange.Engine.Changes.RecordInvocation`).
  """
  @spec settle_run(Ash.UUID.t(), Ash.UUID.t(), Decimal.t(), Decimal.t()) ::
          {:ok, Run.t()} | {:error, term()}
  def settle_run(run_id, stage_id, reserved, actual) do
    with {:ok, run} <- Ash.get(Run, run_id, authorize?: false),
         {:ok, run} <- Engine.settle_spend(run, stage_id, reserved, actual, authorize?: false) do
      correct(run)
    end
  end

  # The ledger's figure wins when it is higher (`metering/FR-035`).
  defp correct(run) do
    with {:ok, spend} <- Meter.run_spend(run),
         :gt <- Decimal.compare(spend, run.spent_usd),
         {:ok, run} <- Engine.correct_spend(run, spend, authorize?: false) do
      {:ok, run}
    else
      _equal_or_unreadable -> {:ok, run}
    end
  end

  @doc """
  Prepares one model call of `context` (`agents/FR-424/S2`): records its
  estimate on the stage and reserves the smallest of the estimate, the
  stage's own cap and what the run has left. Answers the reservation, or
  parks the run when the tenant is at its hard limit or less than one turn
  is left, and answers `:parked`. A call that would fit but for its
  siblings' open reservations answers `:held`: the money is not spent, so
  it waits for them rather than asking anyone to lift.
  """
  @spec open_call(Context.t(), Resolved.t()) ::
          {:ok, Decimal.t() | nil} | :parked | :held
  def open_call(%Context{stage: %Stage{} = stage, run: %Run{} = context_run} = context, resolved) do
    {estimate, basis} = Estimate.of(resolved)

    with :ok <- settle_orphan(context_run, stage),
         {:ok, run} <- Ash.get(Run, context_run.id, authorize?: false),
         :ok <- within_allowance(context, run) do
      unspent = Decimal.sub(run.budget_usd, run.spent_usd)
      amount = reservation(estimate, resolved, Decimal.sub(unspent, run.reserved_usd))

      _ =
        Engine.record_estimate(stage, estimate, Map.put(basis, :reservation_usd, amount),
          authorize?: false
        )

      cond do
        not short?(amount, estimate, resolved) ->
          case reserve(run, stage, amount) do
            {:ok, _run} -> {:ok, amount}
            {:parked, :run_budget} -> :held
            {:error, error} -> tolerate(stage, error)
          end

        short?(reservation(estimate, resolved, unspent), estimate, resolved) ->
          park(context, :run_budget)

        true ->
          :held
      end
    else
      {:parked, limit} -> park(context, limit)
      {:error, error} -> tolerate(stage, error)
    end
  end

  def open_call(_context, _resolved), do: {:ok, nil}

  # One call runs per stage, under its lease, so a reservation the stage
  # still holds when it opens a call belongs to an attempt that died. It is
  # released; what that call cost reaches the run through the ledger
  # correction in `settle/4` (`metering/FR-035`).
  defp settle_orphan(run, stage) do
    with {:ok, %Stage{reserved_usd: %Decimal{} = held} = stage} <-
           Ash.get(Stage, stage.id, authorize?: false),
         true <- Decimal.gt?(held, 0),
         {:ok, _run} <- settle(run, stage, held, Decimal.new(0)) do
      Logger.warning(
        "agents: stage #{stage.id} released #{held} reserved by an attempt that died"
      )

      :ok
    else
      {:error, error} -> {:error, error}
      _nothing_held -> :ok
    end
  end

  defp reservation(estimate, resolved, left) do
    [estimate, resolved.budget_usd, left]
    |> Enum.reject(&is_nil/1)
    |> Enum.min_by(& &1, Decimal)
    |> Decimal.max(0)
  end

  defp short?(amount, estimate, resolved),
    do: Decimal.lt?(amount, Estimate.one_turn(resolved.tier)) and Decimal.lt?(amount, estimate)

  # A budget that cannot be read never stops a call; it launches unreserved.
  defp tolerate(stage, error) do
    Logger.warning("agents: stage #{stage.id} launched unreserved: #{inspect(error)}")
    {:ok, nil}
  end

  defp within_allowance(_context, run) do
    case Meter.period_standing(run.tenant_id) do
      {:ok, %{hard_limit?: true}} -> {:parked, :plan_allowance}
      _within_or_unreadable -> :ok
    end
  end

  @doc """
  Parks the run of `context` on a `:budget_reached` gate on its stage. A
  run already parked on one is left as it is. Answers `:parked`.
  """
  @spec park(Context.t(), limit()) :: :parked
  def park(%Context{run: run, stage: stage}, limit) do
    case Engine.open_gate_for_run(run.id, authorize?: false, not_found_error?: false) do
      {:ok, %Gate{}} ->
        :parked

      _no_gate ->
        case Gates.open(stage, @kind,
               authorize?: false,
               awaited: awaited(run, limit),
               expires_at: expiry(run, limit)
             ) do
          {:ok, _gate} ->
            :parked

          {:error, error} ->
            Logger.warning(
              "agents: run #{run.id} could not park at its budget: #{inspect(error)}"
            )

            :parked
        end
    end
  end

  defp awaited(run, :plan_allowance), do: %{"limit" => "plan_allowance", "run_id" => run.id}
  defp awaited(run, :run_budget), do: %{"limit" => "run_budget", "run_id" => run.id}

  # A hard-limit gate waits the standard time past the renewal that lifts it.
  defp expiry(run, :plan_allowance) do
    case Meter.period_standing(run.tenant_id) do
      {:ok, %{renews_at: %DateTime{} = renews_at}} ->
        DateTime.add(renews_at, Gates.wait_seconds(), :second)

      _unreadable ->
        DateTime.add(Lagrange.Engine.Clock.now(), Gates.wait_seconds(), :second)
    end
  end

  defp expiry(_run, :run_budget),
    do: DateTime.add(Lagrange.Engine.Clock.now(), Gates.wait_seconds(), :second)

  @doc """
  Lifts a `:budget_reached` gate (`agents/FR-426`, `metering/FR-037`):
  raises the run's budget by `amount_usd` (by default its original budget,
  or nothing for a hard limit, which the budget did not cause),
  records who allowed it, and resumes the stage that parked, in one
  transaction.

  The one refusal: a person cannot lift a hard limit, which only a plan
  change or the renewal lifts (`{:error, :hard_limit}`).

  ## Options

    * `:lifted_by` (required) -- `:person`, `:operator`, `:upgrade`, `:renewal` or `:purchase`
    * `:scope` -- the lifter's; its actor is recorded
    * `:amount_usd`, `:reason`
  """
  @spec lift(Gate.t(), keyword()) :: {:ok, Run.t()} | {:error, term()}
  def lift(%Gate{kind: @kind} = gate, opts) do
    lifted_by = Keyword.fetch!(opts, :lifted_by)

    with true <- lifted_by in @lifters || {:error, {:unknown_lifter, lifted_by}},
         {:ok, run} <- Ash.get(Run, gate.run_id, authorize?: false),
         :ok <- may_lift(gate, run, lifted_by, opts) do
      amount = Keyword.get_lazy(opts, :amount_usd, fn -> default_amount(gate, run) end)

      Events.transact([Run, Gate, Stage, TenantAdmission], fn ->
        with {:ok, run} <-
               Engine.raise_budget(
                 run,
                 amount,
                 lifted_by,
                 %{reason: Keyword.get(opts, :reason), actor_ref: actor_ref(opts)},
                 authorize?: false
               ) do
          with {:ok, _resumed} <- Pause.relaunch_gate(gate, authorize?: false) do
            {:ok, run}
          end
        end
      end)
      |> case do
        {:ok, {:ok, run}} -> {:ok, run}
        {:ok, %Run{} = run} -> {:ok, run}
        {:error, error} -> {:error, error}
      end
    end
  end

  def lift(%Gate{kind: kind}, _opts), do: {:error, {:not_a_budget_gate, kind}}

  @doc "`:budget_reached`'s answer: a person's continue lifts the run's budget."
  @spec answer(Gate.t(), map(), Lagrange.Scope.t() | nil) :: {:ok, Run.t()} | {:error, term()}
  def answer(gate, _decision, scope), do: lift(gate, lifted_by: :person, scope: scope)

  defp may_lift(gate, run, :person, opts) do
    cond do
      not same_tenant?(run, Keyword.get(opts, :scope)) ->
        {:error, :forbidden}

      hard_limit?(gate) and
          match?({:ok, %{hard_limit?: true}}, Meter.period_standing(run.tenant_id)) ->
        {:error, :hard_limit}

      true ->
        :ok
    end
  end

  defp may_lift(_gate, _run, _lifter, _opts), do: :ok

  defp same_tenant?(run, %{tenant_id: tenant_id}),
    do: to_string(tenant_id) == to_string(run.tenant_id)

  defp same_tenant?(run, %{tenant: %{id: tenant_id}}),
    do: to_string(tenant_id) == to_string(run.tenant_id)

  defp same_tenant?(_run, _scope), do: false

  @doc """
  What a lift of `gate` adds when no amount is named: the run's original
  budget, or nothing at the hard limit.
  """
  @spec continue_amount(Gate.t()) :: {:ok, Decimal.t()} | {:error, term()}
  def continue_amount(%Gate{kind: @kind} = gate) do
    with {:ok, run} <- Ash.get(Run, gate.run_id, authorize?: false),
         do: {:ok, default_amount(gate, run)}
  end

  @doc "Whether `gate` waits on the tenant's hard limit rather than the run's budget."
  @spec hard_limit?(Gate.t()) :: boolean()
  def hard_limit?(%Gate{awaited: awaited}), do: (awaited || %{})["limit"] == "plan_allowance"

  defp actor_ref(opts) do
    case Keyword.get(opts, :scope) do
      %{actor: %{id: id}} when not is_nil(id) -> to_string(id)
      _none -> nil
    end
  end

  defp default_amount(gate, run) do
    if hard_limit?(gate), do: Decimal.new(0), else: original(run)
  end

  # What the run was admitted with: its budget less every lift since.
  defp original(run) do
    lifted =
      [tenant_ref: to_string(run.tenant_id), run_ref: to_string(run.id)]
      |> Meter.spend_authorizations!()
      |> Enum.reduce(Decimal.new(0), &Decimal.add(&2, &1.amount_usd))

    Decimal.max(Decimal.sub(run.budget_usd, lifted), 0)
  end

  @doc """
  Lifts every run of `tenant_id` parked at the hard limit once the tenant
  has left it, as `by` (a plan change, the period's renewal or a credit
  pack's purchase). Each
  lift is its own; a failed one is logged and the rest go on.
  """
  @spec lift_parked(Ash.UUID.t(), :upgrade | :renewal | :purchase) :: :ok
  def lift_parked(tenant_id, by) when by in [:upgrade, :renewal, :purchase] do
    case Meter.period_standing(tenant_id) do
      {:ok, %{hard_limit?: false}} -> lift_each(parked_at_limit(tenant_id), by)
      _still_at_limit_or_unreadable -> :ok
    end
  end

  @doc """
  The tenants with a run parked at the hard limit: what
  `Lagrange.Engine.Workers.BudgetLiftWorker` sweeps.
  """
  @spec tenants_at_limit() :: [Ash.UUID.t()]
  def tenants_at_limit do
    Gate
    |> Ash.Query.filter(kind == ^@kind and state == :open)
    |> Ash.Query.filter(fragment("(? ->> 'limit') = 'plan_allowance'", awaited))
    |> Ash.Query.select([:id, :tenant_id])
    |> Ash.read!(authorize?: false)
    |> Enum.map(& &1.tenant_id)
    |> Enum.uniq()
  end

  defp parked_at_limit(tenant_id) do
    Gate
    |> Ash.Query.filter(kind == ^@kind and state == :open and tenant_id == ^tenant_id)
    |> Ash.Query.filter(fragment("(? ->> 'limit') = 'plan_allowance'", awaited))
    |> Ash.read!(authorize?: false)
  end

  defp lift_each(gates, by) do
    Enum.each(gates, fn gate ->
      case lift(gate, lifted_by: by) do
        {:ok, _run} ->
          :ok

        {:error, error} ->
          Logger.warning("agents: gate #{gate.id} not lifted on #{by}: #{inspect(error)}")
      end
    end)
  end

  defp stale?(%{errors: errors}) when is_list(errors), do: Enum.any?(errors, &stale?/1)
  defp stale?(%Ash.Error.Changes.StaleRecord{}), do: true
  defp stale?(_error), do: false
end
