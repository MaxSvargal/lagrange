defmodule Lagrange.Engine.Fork do
  @moduledoc """
  Forks a thread at one of its runs (`agents/FR-443`, `agents/FR-444`): a new
  thread in the same project recording its source, and, when the run is
  parked at an open gate, a successor carrying the question. The source is
  never written; the product links its own rows through its lifecycle's
  `on_fork/3`.
  """
  @moduledoc tier: :internal

  alias Lagrange.AshOpts
  alias Lagrange.Engine
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.Lifecycle
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.Successor
  alias Lagrange.Engine.Thread

  require Logger

  @type forked :: %{thread: Thread.t(), run: Run.t() | nil}

  @doc """
  Forks the thread at `source_run_id`. A question that cannot be carried
  leaves a fork of the history alone, with the reason logged, rather than no
  fork.
  """
  @spec fork(String.t(), keyword()) :: {:ok, forked()} | {:error, term()}
  def fork(source_run_id, opts) when is_binary(source_run_id) do
    Keyword.fetch!(opts, :scope)

    case transact(source_run_id, opts, &carry/3) do
      {:error, {:not_carried, reason}} ->
        Logger.warning(
          "fork of run #{source_run_id} carries no open question: #{inspect(reason)}"
        )

        transact(source_run_id, opts, fn _run, _thread, _opts -> {:ok, nil} end)

      forked ->
        forked
    end
  end

  defp transact(source_run_id, opts, carry) do
    Events.transact([Thread, Run, Stage, Gate], fn ->
      with {:ok, run} <- source_run(source_run_id, opts),
           {:ok, source} <- source_thread(run, opts),
           {:ok, thread} <- open(run, source, opts),
           {:ok, successor} <- carry.(run, thread, opts) do
        %{thread: thread, run: successor}
      end
    end)
  end

  defp source_run(run_id, opts) do
    case Engine.get_run(run_id, AshOpts.take(opts)) do
      {:ok, %Run{} = run} -> {:ok, run}
      {:error, _unreadable} -> {:error, :not_found}
    end
  end

  defp source_thread(run, opts) do
    case Engine.get_thread(run.thread_id, AshOpts.take(opts)) do
      {:ok, %Thread{} = thread} -> {:ok, thread}
      {:error, _unreadable} -> {:error, :not_found}
    end
  end

  defp open(run, source, opts) do
    title = Keyword.get_lazy(opts, :title, fn -> default_title(source) end)

    Engine.open_fork(
      run.tenant_id,
      run.project_id,
      source.id,
      run.id,
      %{title: title},
      AshOpts.take(opts)
    )
  end

  defp default_title(%Thread{title: nil}), do: "Untitled (fork)"
  defp default_title(%Thread{title: title}), do: "#{title} (fork)"

  defp carry(run, thread, opts) do
    with {:ok, gates} <- Engine.list_gates_for_run(run.id, AshOpts.take(opts)) do
      case List.last(gates) do
        %Gate{state: :open} = gate -> successor(run, gate, thread, opts)
        _settled -> {:ok, nil}
      end
    end
  end

  defp successor(run, gate, thread, opts) do
    with {:ok, %{run: successor}} <- Successor.build(run, gate, thread.id, opts),
         :ok <- on_fork(run, successor, opts),
         {:ok, carried} <- Engine.get_run(successor.id, AshOpts.take(opts)) do
      {:ok, carried}
    else
      {:error, reason} -> {:error, {:not_carried, reason}}
    end
  end

  defp on_fork(run, successor, opts) do
    case Lifecycle.on_fork(Pipelines.lifecycle(run), run.id, successor.id, opts) do
      :ok -> :ok
      {:error, reason} -> {:error, {:not_forked, run.id, reason}}
    end
  end
end
