defmodule Lagrange.Engine.Successor do
  @moduledoc """
  Builds a successor of a run parked at `gate`, in `thread_id`: admitted,
  started at the asking role, given a finished copy of the asking stage and
  parked at a gate of the same kind with the same `awaited`
  (`agents/FR-444`). Shared by `Lagrange.Engine.Continuation` and
  `Lagrange.Engine.Fork`; it never touches `run` or `gate`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine
  alias Lagrange.Engine.Admission
  alias Lagrange.Engine.RunWorkspace
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.StageProducts
  alias Lagrange.AshOpts

  @spec build(Run.t(), Gate.t(), String.t(), keyword()) ::
          {:ok, %{run: Run.t(), gate: Gate.t()}} | {:error, term()}
  def build(%Run{} = run, %Gate{} = gate, thread_id, opts) when is_binary(thread_id) do
    with {:ok, asked_at} <- fetch_stage(gate.stage_id, opts),
         {:ok, successor} <- admit(run, asked_at.role, thread_id, opts),
         :ok <- Admission.occupy(successor, AshOpts.take(opts)),
         {:ok, successor} <-
           Engine.start_run(successor, %{current_stage: asked_at.role}, AshOpts.take(opts)),
         {:ok, anchor} <- copy_stage(successor, asked_at, opts),
         {:ok, reopened} <- Gates.open(anchor, gate.kind, reopen_opts(gate, opts)) do
      {:ok, %{run: successor, gate: reopened}}
    end
  end

  defp fetch_stage(stage_id, opts) do
    case Engine.get_stage(stage_id, AshOpts.take(opts)) do
      {:ok, stage} -> {:ok, stage}
      {:error, reason} -> {:error, {:stage_not_found, stage_id, reason}}
    end
  end

  @doc false
  @spec admit(Run.t(), atom(), String.t(), keyword()) :: {:ok, Run.t()} | {:error, term()}
  def admit(run, role, thread_id, opts) do
    Engine.admit_run(
      %{
        tenant_id: run.tenant_id,
        thread_id: thread_id,
        project_id: run.project_id,
        environment_id: RunWorkspace.environment_id(run),
        instruction: run.instruction,
        starting_stage: role,
        route: run.route,
        route_decided_by: run.route_decided_by,
        route_reason: run.route_reason,
        route_facts: run.route_facts,
        origin: run.origin,
        experiment_arm_id: run.experiment_arm_id,
        scope_snapshot: run.scope_snapshot
      },
      AshOpts.take(opts)
    )
  end

  # ⚠️ A finished copy, not the old row. `Gates.decide/4` resumes at the role
  # after the gate's stage and hands off that stage's output, and a gate
  # anchored on another run's stage would do both for the wrong run.
  #
  # A stage still open when it asked has asked successfully: its copy is `:ok`.
  defp copy_stage(successor, asked_at, opts) do
    with {:ok, stage} <-
           Engine.begin_stage(
             %{
               run_id: successor.id,
               role: asked_at.role,
               pass: asked_at.pass,
               attempt: 1,
               input: asked_at.input
             },
             AshOpts.take(opts)
           ) do
      Engine.finish_stage(
        stage,
        asked_at.outcome || :ok,
        %{output: StageProducts.get(asked_at, :output)},
        AshOpts.take(opts)
      )
    end
  end

  defp reopen_opts(gate, opts),
    do: opts |> Keyword.take([:scope, :authorize?]) |> Keyword.put(:awaited, gate.awaited)
end
