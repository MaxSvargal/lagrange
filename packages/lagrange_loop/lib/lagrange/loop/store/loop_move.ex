defmodule Lagrange.Loop.Store.LoopMove do
  @moduledoc """
  The allowed moves of a loop's state (`coding-loop/FR-294`) and the keys a
  live loop holds on its changes (`coding-loop/FR-293`). A row with no
  outcome is `running`. A refused move records `transition_refused` and
  fails the action, writing nothing else. `start` takes one key per change
  in its transaction; a move to an outcome other than `waiting` gives them
  back in its own.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Expr
  require Ash.Query
  require Logger

  alias Lagrange.Loop.Store.{Event, Lease, Loop, TaskRun}

  @ends [:converged, :stalled, :refused, :failed, :stopped, :abandoned]
  @moves %{
    finish: %{running: [:waiting | @ends], waiting: @ends},
    park: %{running: [:waiting]},
    resume: %{waiting: [:running]}
  }
  @targets %{park: :waiting, resume: :running}

  @impl true
  def change(%{action: %{name: :start}} = changeset, _opts, _context),
    do: Ash.Changeset.after_action(changeset, &take/2)

  def change(changeset, _opts, _context) do
    action = changeset.action.name
    to = @targets[action] || Ash.Changeset.get_attribute(changeset, :outcome) || :running
    from = current(changeset.data)

    if to in (get_in(@moves, [action, from]) || []) do
      changeset
      |> Ash.Changeset.force_change_attribute(:outcome, if(to == :running, do: nil, else: to))
      |> Ash.Changeset.filter(held(from))
      |> finished(to)
      |> Ash.Changeset.after_action(fn cs, loop -> moved(loop, to, cs) end)
    else
      refuse(changeset, action, from, to)
    end
  end

  defp finished(changeset, to) when to in @ends,
    do: Ash.Changeset.force_change_attribute(changeset, :finished_at, DateTime.utc_now())

  defp finished(changeset, _to), do: changeset

  @doc """
  Records a loop over `params` and takes its changes' keys. `{:refused, text}`
  names each held change, the loop holding it and, for a waiting loop, its ask.
  """
  @spec start(map()) :: {:ok, struct()} | {:refused, String.t()} | {:error, term()}
  def start(params) do
    case Ash.create(Loop, params, action: :start) do
      {:ok, loop} ->
        {:ok, loop}

      {:error, error} ->
        case holders(params[:repo_root], params[:changes] || []) do
          [] -> {:error, error}
          held -> {:refused, Enum.join(held, "; ")}
        end
    end
  end

  @doc """
  Splits `changes` before a start: `{out, rest}`, `out` each change a
  `waiting` loop holds with that loop's open run, `rest` the changes to
  start. A change a `running` loop holds, or no change left, leaves `out`
  empty and `rest` whole, so `start/1` refuses.
  """
  @spec held_out(Path.t(), [String.t()]) :: {[{String.t(), struct() | nil}], [String.t()]}
  def held_out(root, changes) do
    held =
      for lease <-
            Lease |> Ash.Query.filter(repo_root == ^root and change in ^changes) |> Ash.read!(),
          {:ok, loop} = Ash.get(Loop, lease.loop_id),
          do: {lease.change, loop}

    out = for {change, %{outcome: :waiting} = loop} <- held, do: {change, open_run(loop.id)}

    if out == [] or length(out) < length(held) or changes -- Enum.map(out, &elem(&1, 0)) == [],
      do: {[], changes},
      else: {out, changes -- Enum.map(out, &elem(&1, 0))}
  end

  defp open_run(id) do
    runs = TaskRun |> Ash.Query.for_read(:of_loop, %{loop_id: id}) |> Ash.read!()
    Enum.find(runs, &(&1.state == :waiting)) || Enum.find(runs, &(&1.state == :running))
  end

  @doc "Finishes `loop` with `outcome`, logging a refused move; returns the loop as stored."
  def finish(loop, outcome), do: moved_or_logged(loop, %{outcome: outcome}, :finish)

  @doc "Parks `loop` on its waiting runs; it keeps its keys."
  def park(loop) do
    case Ash.update(loop, %{epoch: epoch(loop)}, action: :park) do
      {:ok, loop} -> {:ok, loop}
      {:error, error} -> log(loop, error)
    end
  end

  @doc """
  Finishes each `waiting` loop of `root` none of whose runs waits or runs
  with the outcome of its newest run (`coding-loop/FR-293`); the loops settled.
  """
  @spec settle(Path.t()) :: [struct()]
  def settle(root) do
    Loop
    |> Ash.Query.filter(repo_root == ^root and outcome == :waiting)
    |> Ash.read!()
    |> Enum.flat_map(&settle_loop/1)
  end

  @doc """
  Gives back each key of `root` whose loop ended with an outcome other than
  `waiting`, recording a `key_given_back` event (`coding-loop/FR-10008`);
  the changes freed.
  """
  @spec give_back_ended(Path.t()) :: [String.t()]
  def give_back_ended(root) do
    for lease <- Lease |> Ash.Query.filter(repo_root == ^root) |> Ash.read!(),
        {:ok, %{outcome: outcome} = loop} <- [Ash.get(Loop, lease.loop_id)],
        outcome in @ends do
      Ash.destroy!(lease, action: :give_back)

      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: lease.change,
          kind: "key_given_back",
          data: %{"loop" => loop.id, "outcome" => to_string(outcome), "holder" => lease.holder}
        },
        action: :record
      )

      lease.change
    end
  end

  @doc """
  Takes the keys of the loops of `root` live by `coding-loop/FR-293` that
  hold none, newest first, at epoch 1 (design D5): a running loop's expire
  `stale_after` from now, a waiting loop's never; a loop one of whose changes
  is held takes none (SCR-009). The loops that took their keys.
  """
  @spec adopt(Path.t()) :: [struct()]
  def adopt(root), do: root |> keyless() |> Enum.filter(&adopted?/1)

  @doc "The loops of `root` live by `coding-loop/FR-293` that hold no key, newest first."
  @spec keyless(Path.t()) :: [struct()]
  def keyless(root) do
    held = for l <- Lease |> Ash.Query.filter(repo_root == ^root) |> Ash.read!(), do: l.loop_id

    open =
      for r <-
            TaskRun
            |> Ash.Query.filter(repo_root == ^root and state in [:waiting, :running])
            |> Ash.read!(),
          uniq: true,
          do: r.loop_id

    Loop
    |> Ash.Query.filter(
      repo_root == ^root and id not in ^held and
        (is_nil(outcome) or (outcome == :waiting and id in ^open))
    )
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.read!()
  end

  defp adopted?(loop) do
    expires =
      if loop.outcome != :waiting,
        do: DateTime.add(DateTime.utc_now(), Lease.stale_after())

    params = %{loop_id: loop.id, repo_root: loop.repo_root, holder: Lease.holder()}

    taken =
      Ash.transact(Lease, fn ->
        for change <- loop.changes || [] do
          case Ash.create(Lease, Map.merge(params, %{change: change, expires_at: expires}),
                 action: :take
               ) do
            {:ok, _} -> change
            {:error, _} -> Ash.DataLayer.rollback(Lease, :held)
          end
        end
      end)

    match?({:ok, [_ | _]}, taken)
  end

  @doc "Settles a loop, or the loop of an id, when it waits on no run; `[loop]` or `[]`."
  def settle_loop(%Loop{} = loop) do
    runs = TaskRun |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id}) |> Ash.read!()

    if loop.outcome == :waiting and not Enum.any?(runs, &(&1.state in [:waiting, :running])) do
      outcome = runs |> List.last() |> then(&((&1 && &1.state) || :converged))
      [finish(loop, outcome)]
    else
      []
    end
  end

  def settle_loop(id) when is_binary(id) do
    case Ash.get(Loop, id) do
      {:ok, loop} -> settle_loop(loop)
      _ -> []
    end
  end

  defp moved_or_logged(loop, params, action) do
    case Ash.update(loop, params, action: action) do
      {:ok, loop} -> loop
      {:error, error} -> elem(log(loop, error), 1)
    end
  end

  defp log(loop, error) do
    Logger.warning("loop #{loop.id}: #{Exception.message(error)}")
    {:error, Ash.get!(Loop, loop.id)}
  end

  defp epoch(loop) do
    case leases_of(loop.id) do
      [lease | _] -> lease.epoch
      [] -> 1
    end
  end

  defp take(changeset, loop) do
    holder = Lease.holder()

    Enum.reduce_while(loop.changes, {:ok, loop}, fn change, ok ->
      params = %{
        repo_root: loop.repo_root,
        change: change,
        loop_id: loop.id,
        holder: holder
      }

      case Ash.create(Lease, params, action: :take) do
        {:ok, _} ->
          {:cont, ok}

        {:error, _} ->
          {:halt,
           {:error,
            Ash.Error.Changes.InvalidChanges.exception(
              fields: [:changes],
              message: "change #{change} is held by a live loop",
              value: changeset.attributes[:changes]
            )}}
      end
    end)
  end

  # `coding-loop/FR-301`: a parked loop's keys never expire; a resumed one's
  # get the resuming holder, the next epoch and a running expiry.
  defp moved(loop, :waiting, _cs), do: hand_over(loop, fn _ -> %{expires_at: nil} end)

  defp moved(loop, :running, cs) do
    holder = Ash.Changeset.get_argument(cs, :holder)
    expires = DateTime.add(DateTime.utc_now(), Lease.stale_after())
    hand_over(loop, &%{holder: holder, epoch: &1.epoch + 1, expires_at: expires})
  end

  defp moved(loop, _to, _cs) do
    Lease
    |> Ash.Query.filter(loop_id == ^loop.id)
    |> Ash.bulk_destroy!(:give_back, %{}, strategy: [:atomic, :stream], return_errors?: true)

    {:ok, loop}
  end

  defp hand_over(loop, params) do
    for lease <- leases_of(loop.id), do: Ash.update!(lease, params.(lease), action: :hand_over)
    {:ok, loop}
  end

  defp leases_of(id), do: Lease |> Ash.Query.filter(loop_id == ^id) |> Ash.read!()

  defp holders(root, changes), do: for({_, _, text} <- holding(root, changes), do: text)

  @doc "The changes of `root` a loop holds a key on: change => holding loop."
  @spec leased(Path.t()) :: %{String.t() => struct()}
  def leased(root) do
    for lease <- Lease |> Ash.Query.filter(repo_root == ^root) |> Ash.read!(),
        {:ok, loop} <- [Ash.get(Loop, lease.loop_id)],
        into: %{},
        do: {lease.change, loop}
  end

  @doc "Each of `changes` a loop holds: `{change, loop, text}`, the text naming the loop and its ask."
  @spec holding(Path.t(), [String.t()]) :: [{String.t(), struct(), String.t()}]
  def holding(root, changes) do
    for lease <-
          Lease |> Ash.Query.filter(repo_root == ^root and change in ^changes) |> Ash.read!(),
        {:ok, loop} = Ash.get(Loop, lease.loop_id) do
      {lease.change, loop, "change #{lease.change} is held by loop #{loop.id}" <> ask(loop)}
    end
  end

  defp ask(%{outcome: :waiting, id: id}) do
    asks =
      for run <- TaskRun |> Ash.Query.for_read(:of_loop, %{loop_id: id}) |> Ash.read!(),
          run.state == :waiting,
          do: run.ask

    " (waiting: " <> Enum.join(asks, "; ") <> ")"
  end

  defp ask(_), do: " (running)"

  defp current(%{id: id}) do
    case Ash.get(Loop, id) do
      {:ok, %{outcome: outcome}} -> outcome || :running
      _ -> :running
    end
  end

  defp held(:running), do: Ash.Expr.expr(is_nil(outcome) or outcome == :running)
  defp held(from), do: Ash.Expr.expr(outcome == ^from)

  defp refuse(changeset, action, from, to) do
    loop = changeset.data

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: loop.repo_root,
        change: List.first(loop.changes || []),
        kind: "transition_refused",
        data: %{
          "loop" => loop.id,
          "from" => to_string(from),
          "to" => to_string(to),
          "action" => to_string(action)
        }
      },
      action: :record
    )

    Ash.Changeset.add_error(
      changeset,
      Ash.Error.Changes.InvalidChanges.exception(
        fields: [:outcome],
        message: "loop #{loop.id} cannot move from #{from} to #{to} by #{action}"
      )
    )
  end
end
