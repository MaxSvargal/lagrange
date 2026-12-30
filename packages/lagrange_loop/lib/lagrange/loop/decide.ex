defmodule Lagrange.Loop.Decide do
  @moduledoc """
  One winner per waiting item (`coding-loop/FR-206`). `decide/4` decides
  an inbox item, a run's ask or a draft's approval in one transaction that
  locks the item's row: an act refused as invalid writes nothing, the
  first valid act records its decision, person, surface and time and then
  takes its effect once, a repeat of that act reports `already applied`,
  and any other later act is refused with `already decided by NAME at
  TIME` and appends an `item_conflict` event. `escalate/3` addresses an
  undecided item to the person and is refused as a later act on a decided
  one.

  A target is `{:item, id}` (an inbox item, by id or prefix), `{:run, id}`
  (a parked run's ask) or `{:approval, change, version}` (a planned draft
  awaiting approval at `version`, the addressee given by `:addressee`).
  `{:cause, id}` decides every waiting run of a cause or ask group of
  `Lagrange.Loop.Causes` (`coding-loop/FR-433`), each as its own `{:run, id}`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Causes, Inbox, Orchestrator, Settle, Stalls}
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.{Event, Item, TaskRun}

  @notices ["notice", "digest"]

  @type target ::
          {:item, String.t()}
          | {:run, String.t()}
          | {:cause, String.t()}
          | {:approval, String.t(), String.t()}

  @doc """
  Decides `target` of `root` with `answer`. Options: the `:person`,
  `:surface` and `:session` of `Lagrange.Loop.Orchestrator.put/5`, `:by`
  (`:person`, the default, or `:orchestrator`), `:addressee` (an
  approval's), and `:effect`, a function of the decided target and the
  answer returning `:ok`, `{:ok, term}` or `{:error, text}` (default: an
  item closes, and a run's ask keeps its item open and decided for the
  watch to deliver, `coding-loop/FR-461`, marked `queued` until a delivery
  unit takes it, `coding-loop/FR-553`, returning `:recorded`; a stalled run's
  item is kept for the watch to start its change again, `coding-loop/FR-2151`,
  returning `:restart`). A failed
  effect clears the decision; a run's item closes after any other effect.
  `{:ok, :decided, effect_result}`, `{:ok, :already_applied}` or
  `{:error, text}`. An ask item named as `{:item, id}` decides its run
  while the run waits, and once the run ended or is gone closes with the
  reason, `{:ok, :closed, reason}` (`coding-loop/FR-737`).

  Of a cause, `:names` are the base's change names and the effect's result is
  a list of `{run, outcome}`, oldest run first: `:recorded`, `:gone` (the run
  no longer waits on an answer), `:person` (the orchestrator leaves the
  person's ask) or `{:refused, text}`. Each answered run's item holds the
  cause's ID under `"cause"`, which its delivery records.
  """
  @spec decide(Path.t(), target(), String.t(), keyword()) ::
          {:ok, :decided, term()}
          | {:ok, :already_applied}
          | {:ok, :closed, String.t()}
          | {:error, String.t()}
  def decide(root, target, answer, opts \\ [])

  def decide(root, {:cause, id}, answer, opts) do
    {names, opts} = Keyword.pop(opts, :names, [])
    opts = delegated(root, opts)

    case Causes.members(root, id, names) do
      nil ->
        {:error, "no cause or ask group #{id} waits in #{Path.basename(root)}"}

      members ->
        {:ok, :decided, Enum.map(members, &{&1, decide_member(root, &1, {id, answer}, opts)})}
    end
  end

  def decide(root, {:item, id} = target, answer, opts) do
    case ask_of(root, id) do
      {:open, run} -> decide(root, {:run, run.id}, answer, opts)
      {:ended, item, run} -> {:ok, :closed, Inbox.close_held(item, run)}
      nil -> held_decide(root, target, answer, opts)
    end
  end

  def decide(root, target, answer, opts), do: held_decide(root, target, answer, opts)

  defp held_decide(root, target, answer, opts) do
    opts = delegated(root, opts)
    by = Orchestrator.by(opts)
    act = Map.put(by, :decision, answer)

    result =
      Ash.transact(
        [Item, TaskRun],
        fn ->
          with {:ok, held} <- locked(root, target, opts),
               :ok <- valid(held, answer, opts),
               do: settle(held, as_delegate(act, held.item, opts))
        end
      )

    case unwrap(result) do
      {:won, held} ->
        apply_effect(root, held, answer, opts)

      {:already, _held} ->
        {:ok, :already_applied}

      {:later, held} ->
        conflict(root, held, by, "decide")

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  The open undecided items of `root` of `kind` (`"*"` for any) whose key matches
  `glob` (`nil` for any), settled with `answer` in one update under `apply: true`
  (`coding-loop/FR-12432`), by the actor of `decide/4`'s options. `taken` are the
  items (settled or, without `:apply`, to settle), `person` the count an
  orchestrator leaves to the person, and `asks` the waiting runs left to answer.
  """
  @spec match(Path.t(), {String.t(), String.t() | nil}, String.t(), keyword()) :: %{
          taken: [struct()],
          person: non_neg_integer(),
          asks: non_neg_integer()
        }
  def match(root, {kind, glob}, answer, opts) do
    name = Repository.name(root)

    query =
      Ash.Query.filter(
        Item,
        (repo_root == ^root or (repo_root == ^name and kind in ["steward", "alert"])) and
          is_nil(closed_at) and is_nil(decision) and is_nil(target)
      )

    query = if kind == "*", do: query, else: Ash.Query.filter(query, kind == ^kind)
    query = if glob, do: Ash.Query.filter(query, like(key, ^like(glob))), else: query

    {query, person} =
      if opts[:by] == :orchestrator,
        do:
          {Ash.Query.filter(query, addressee != "person"),
           query |> Ash.Query.filter(addressee == "person") |> Ash.count!()},
        else: {query, 0}

    asks =
      for run <- Inbox.waiting(root),
          run.ask && is_nil(glob) && kind in ["*", ask_kind(run.ask)],
          do: run

    %{taken: taken(query, answer, opts), person: person, asks: length(asks)}
  end

  defp taken(query, answer, opts) do
    if opts[:apply] do
      by = Orchestrator.by(opts)

      attrs = %{
        decision: answer,
        decided_by: by.person,
        decided_surface: by.surface,
        decided_session: by.session
      }

      Ash.bulk_update!(query, :settle, attrs,
        strategy: :atomic,
        return_records?: true,
        return_errors?: true
      ).records
    else
      query |> Ash.Query.select([:kind, :addressee, :key, :reason]) |> Ash.read!()
    end
  end

  defp like(glob) do
    glob
    |> String.replace(~r/[\\%_]/, "\\\\\\0")
    |> String.replace("*", "%")
    |> String.replace("?", "_")
  end

  # One run of a cause: a refused one is read again, as it may have moved on.
  defp decide_member(root, run, {id, answer}, opts) do
    if Keyword.get(opts, :by, :person) == :orchestrator and is_nil(opts[:delegation]) and
         addressee(root, run) == "person" do
      :person
    else
      case decide(root, {:run, run.id}, answer, opts) do
        {:ok, :decided, _} ->
          mark_cause(root, run, id)
          :recorded

        {:ok, :already_applied} ->
          :gone

        {:error, reason} ->
          if open?(root, run), do: {:refused, reason}, else: :gone
      end
    end
  end

  defp open?(root, run) do
    Ash.get!(TaskRun, run.id).state == :waiting and
      not match?(%{decision: d} when not is_nil(d), open_hold(root, "ask:" <> run.id))
  end

  defp mark_cause(root, run, id) do
    item = open_hold(root, "ask:" <> run.id)
    Ash.update!(item, %{data: Map.put(item.data, "cause", id)}, action: :fold)
  end

  @doc """
  Addresses the undecided `target` of `root` to the person; a decided one
  is refused as a later act, naming who decided it. `on_wait` gets the item
  with `:reason`, why it is theirs (`coding-loop/FR-054`). Other options as
  `decide/4`.
  """
  @spec escalate(Path.t(), target(), keyword()) :: {:ok, struct()} | {:error, String.t()}
  def escalate(root, target, opts \\ []) do
    by = Orchestrator.by(opts)

    result =
      Ash.transact([Item, TaskRun], fn ->
        with {:ok, held} <- locked(root, target, opts) do
          case held.item do
            %{decision: nil} = item -> {:escalated, Ash.update!(item, %{}, action: :escalate)}
            _ -> {:later, held}
          end
        end
      end)

    case unwrap(result) do
      {:escalated, item} ->
        told(item, opts[:reason] || "escalated")
        {:ok, item}

      {:later, held} ->
        conflict(root, held, by, "escalate")

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp told(%{target: "ask:" <> id}, reason),
    do: TaskRun |> Ash.get!(id) |> Inbox.tell_person(nil, reason)

  defp told(item, reason) do
    data = Map.merge(item.data || %{}, %{"item" => item.id, "asks" => item.reason})

    Inbox.announce(item.repo_root, nil, %{
      kind: item.kind,
      change: item.change,
      reason: reason,
      data: data
    })
  end

  @doc """
  The addressee of the waiting run `run` of `root`: the one its decision
  item names once escalated, else the person for a filed change request
  and the orchestrator for any other ask.
  """
  @spec addressee(Path.t(), struct()) :: String.t()
  def addressee(root, run), do: addressees(root, [run])[run.id]

  @doc "`addressee/2` of each of `runs` by run id, in one query."
  @spec addressees(Path.t(), [struct()]) :: %{String.t() => String.t()}
  def addressees(root, runs) do
    targets = Enum.map(runs, &("ask:" <> &1.id))

    held =
      Item
      |> Ash.Query.filter(repo_root == ^root and target in ^targets and is_nil(closed_at))
      |> Ash.read!()
      |> Map.new(&{&1.target, &1.addressee})

    Map.new(runs, &{&1.id, held["ask:" <> &1.id] || ask_addressee(&1.ask)})
  end

  @doc "The target `id` names in `root`: an inbox item when one has that id or prefix, else a run's ask."
  @spec target(Path.t(), String.t()) :: target()
  def target(root, id), do: if(find_item(root, id), do: {:item, id}, else: {:run, id})

  @doc """
  The run `id` names in `root` (`coding-loop/FR-1628`): the one run whose id
  starts with `id`, else the one waiting run of the loop whose id starts with
  `id`, else of the change named `id`. Several waiting runs are refused with
  their ids, none with what was looked up.
  """
  @spec run_for(Path.t(), String.t()) :: {:ok, struct()} | {:error, String.t()}
  def run_for(root, id) do
    case find_run(root, id) do
      nil -> waiting_for(root, id)
      run -> {:ok, run}
    end
  end

  defp waiting_for(root, id) do
    waiting =
      TaskRun
      |> Ash.Query.filter(repo_root == ^root and state == :waiting)
      |> Ash.Query.sort(inserted_at: :asc)
      |> Ash.read!()

    of_loop =
      if uuid_prefix?(id),
        do: Enum.filter(waiting, &String.starts_with?(&1.loop_id, id)),
        else: []

    found = if of_loop == [], do: Enum.filter(waiting, &(&1.change == id)), else: of_loop

    case found do
      [run] ->
        {:ok, run}

      [] ->
        {:error,
         "no run #{id} in #{Path.basename(root)}, and no loop or change #{id} has a waiting run"}

      runs ->
        {:error,
         "#{length(runs)} runs wait on #{id}; answer one of them by its run id: " <>
           Enum.map_join(runs, ", ", &short(&1.id))}
    end
  end

  @doc """
  The `ids` that can name no target of `root` (`coding-loop/FR-12411`): neither
  the start of an id nor a change that has a run. They are words of a text
  that was not quoted.
  """
  @spec words(Path.t(), [String.t()]) :: [String.t()]
  def words(root, ids) do
    case Enum.reject(ids, &(uuid_prefix?(&1) and String.length(&1) >= 4)) do
      [] ->
        []

      names ->
        TaskRun
        |> Ash.Query.filter(repo_root == ^root and change in ^names)
        |> Ash.Query.distinct(:change)
        |> Ash.Query.select([:change])
        |> Ash.read!()
        |> then(&(names -- Enum.map(&1, fn run -> run.change end)))
    end
  end

  @doc "Clears the decision on `target` of `root`, as a failed effect does: the item waits again."
  @spec undecide(Path.t(), target()) :: :ok
  def undecide(root, target) do
    case Ash.transact([Item, TaskRun], fn -> locked(root, target, []) end) |> unwrap() do
      {:ok, %{item: %{decision: d} = item}} when not is_nil(d) ->
        Ash.update!(item, %{}, action: :undecide)
        :ok

      _ ->
        :ok
    end
  end

  # The item's row, locked for the rest of the transaction, with what the
  # act needs to know of its target: `%{item:, kind:, addressee:, run:}`.
  defp locked(root, {:item, id}, _opts) do
    case find_item(root, id) do
      nil -> {:error, "no item #{id} waits in #{Path.basename(root)}"}
      item -> {:ok, held(lock_item(item.id), item.kind, nil)}
    end
  end

  defp locked(root, {:run, id}, _opts) do
    case run_for(root, id) do
      {:error, reason} ->
        {:error, reason}

      {:ok, run} ->
        run = lock(TaskRun, run.id)
        target = "ask:" <> run.id

        cond do
          run.state == :waiting ->
            item =
              open_hold(root, target) ||
                Ash.create!(
                  Item,
                  %{
                    repo_root: root,
                    kind: ask_kind(run.ask),
                    addressee: ask_addressee(run.ask),
                    change: run.change,
                    task: run.task,
                    reason: TaskRun.asked(run),
                    target: target
                  },
                  action: :hold,
                  upsert?: true,
                  upsert_identity: :open_target,
                  upsert_fields: [:target]
                )

            {:ok, held(lock_item(item.id), item.kind, run)}

          run.state == :stalled ->
            stalled(root, run)

          item = last_decided(root, target) ->
            {:ok, held(item, item.kind, run)}

          true ->
            {:error, "run #{short(run.id)} does not wait on an ask: it is #{run.state}"}
        end
    end
  end

  defp locked(root, {:approval, change, version}, opts) do
    item =
      Ash.create!(
        Item,
        %{
          repo_root: root,
          kind: "approval",
          addressee: Keyword.get(opts, :addressee, "orchestrator"),
          change: change,
          reason: "a planned draft waits for approval",
          target: "approval:#{change}:#{version}"
        },
        action: :hold,
        upsert?: true,
        upsert_identity: :open_target,
        upsert_fields: [:target]
      )

    {:ok, held(lock_item(item.id), "approval", nil)}
  end

  # `coding-loop/FR-2151`: the answer to a stalled run, while its loop is its
  # change's newest, is held by the stall's open item, else by a `restart:` one.
  defp stalled(root, run) do
    case Stalls.newest(root, run.change) do
      %{id: id} when id != run.loop_id ->
        {:error, "run #{short(run.id)} stalled and is superseded by loop #{short(id)}"}

      _ ->
        item =
          Inbox.keyed(root, Stalls.key(run.change, run.loop_id)) ||
            Ash.create!(
              Item,
              %{
                repo_root: root,
                kind: "stalled",
                addressee: "person",
                change: run.change,
                task: run.task,
                reason: "task #{run.task} stalled",
                target: Stalls.target(run)
              },
              action: :hold
            )

        {:ok, held(lock_item(item.id), "stalled", run)}
    end
  end

  defp held(item, kind, run), do: %{item: item, kind: kind, run: run}

  @doc """
  The grant under which the person of `root` delegates their items to the
  orchestrator, the estate's `person_delegate: [to: :orchestrator, grant: N]`
  of `root`'s repository (`coding-loop/FR-10302`), or nil.
  """
  @spec delegation(Path.t()) :: String.t() | nil
  def delegation(root), do: Gatehouse.Estate.person_grant(root)

  defp delegated(root, opts) do
    if Keyword.get(opts, :by) == :orchestrator,
      do: Keyword.put_new_lazy(opts, :delegation, fn -> delegation(root) end),
      else: opts
  end

  defp as_delegate(act, %{addressee: "person"}, opts) do
    case opts[:delegation] do
      nil -> act
      grant -> %{act | person: "orchestrator (delegated, grant #{grant})"}
    end
  end

  defp as_delegate(act, _item, _opts), do: act

  # An act that would not be allowed to decide the item: the orchestrator
  # deciding the person's item (`coding-loop/FR-054`) but one whose run waits on
  # the machine (`coding-loop/FR-10197`), an answer the item
  # does not offer, or an item already closed undecided. It writes nothing.
  defp valid(%{item: %{decision: d}}, _answer, _opts) when not is_nil(d), do: :ok

  defp valid(%{item: item, kind: kind} = held, answer, opts) do
    options = options(item, kind)
    machine? = Settle.machine_ask?(held.run && held.run.ask)

    cond do
      kind in @notices ->
        {:error, "item #{short(item.id)} is a #{kind}: it waits on no decision"}

      item.closed_at != nil ->
        {:error, "item #{short(item.id)} is closed"}

      Keyword.get(opts, :by, :person) == :orchestrator and item.addressee == "person" and
        not machine? and is_nil(opts[:delegation]) ->
        {:error,
         "item #{short(item.id)} is addressed to the person, so the orchestrator may not decide it (escalation: #{item.reason})"}

      String.trim(answer) == "" ->
        {:error, "an answer to item #{short(item.id)} cannot be empty"}

      options != nil and answer not in options ->
        {:error,
         "item #{short(item.id)} does not offer #{inspect(answer)}: it offers #{Enum.join(options, ", ")}"}

      true ->
        :ok
    end
  end

  defp options(_item, "approval"), do: ["approve"]
  defp options(%{data: %{"options" => [_ | _] = options}}, _kind), do: options
  defp options(_item, _kind), do: nil

  defp settle(%{item: %{decision: nil} = item} = held, act) do
    item =
      Ash.update!(
        item,
        %{
          decision: act.decision,
          decided_by: act.person,
          decided_surface: act.surface,
          decided_session: act.session
        },
        action: :decide
      )

    {:won, %{held | item: item}}
  end

  defp settle(%{item: item} = held, act) do
    if item.decided_by == act.person and item.decided_surface == act.surface and
         item.decision == act.decision,
       do: {:already, held},
       else: {:later, held}
  end

  defp apply_effect(root, held, answer, opts) do
    effect = Keyword.get(opts, :effect, &default_effect(root, &1, &2, opts))

    case effect.(held_target(held), answer) do
      {:error, reason} ->
        Ash.update!(held.item, %{}, action: :undecide)
        {:error, reason}

      result ->
        if held.run && result not in [:recorded, :restart],
          do: Ash.update!(held.item, %{}, action: :close)

        {:ok, :decided, result}
    end
  end

  defp held_target(%{run: nil, item: item}), do: {:item, item}
  defp held_target(%{run: run, item: item}), do: {:run, run, item}

  defp default_effect(_root, {:item, %{kind: "approval"}}, _answer, _opts),
    do: {:error, "an approval's effect is the approval commit, which its caller makes"}

  defp default_effect(_root, {:item, item}, _answer, _opts) do
    Ash.update!(item, %{}, action: :close)
    :ok
  end

  defp default_effect(_root, {:run, %{state: :stalled}, _item}, _answer, _opts), do: :restart

  defp default_effect(_root, {:run, _run, item}, _answer, _opts) do
    Lagrange.Loop.Delivery.mark(item, "queued")
    :recorded
  end

  defp conflict(root, %{item: item}, by, command) do
    Ash.create!(
      Event,
      %{
        repo_root: root,
        change: item.change,
        task: item.task,
        kind: "item_conflict",
        data: %{
          "item" => item.target || item.id,
          "command" => command,
          "winner" => item.decided_by,
          "decision" => item.decision,
          "loser" => by.person,
          "surface" => by.surface
        }
      },
      action: :record
    )

    {:error, "already decided by #{item.decided_by} at #{at(item.decided_at)}: #{item.decision}"}
  end

  defp unwrap({:ok, result}), do: result
  defp unwrap({:error, %{} = error}), do: {:error, Exception.message(error)}
  defp unwrap({:error, reason}), do: {:error, reason}

  # The one row of `root` whose id starts with `id`; none for an id that is
  # not a uuid prefix or names more than one row.
  defp find_item(root, id) do
    if uuid_prefix?(id) do
      Item
      |> Ash.Query.filter(
        repo_root == ^root and (is_nil(target) or is_nil(closed_at)) and kind not in ^@notices
      )
      |> Ash.Query.filter(fragment("?::text LIKE ? || '%'", id, ^id))
      |> Ash.read!()
      |> only()
    end
  end

  # `coding-loop/FR-737`: an open ask item named by its id stands for its run, which
  # takes the decision while it waits or runs; an ended or gone run closes the item.
  defp ask_of(root, id) do
    with %{target: "ask:" <> run_id, closed_at: nil} = item <- find_item(root, id) do
      run = TaskRun |> Ash.Query.filter(id == ^run_id) |> Ash.read_one!()

      if run && run.state in [:waiting, :running],
        do: {:open, run},
        else: {:ended, item, run}
    else
      _ -> nil
    end
  end

  defp find_run(root, id) do
    if uuid_prefix?(id) do
      TaskRun
      |> Ash.Query.for_read(:in_repo, %{repo_root: root, prefix: id})
      |> Ash.read!()
      |> only()
    end
  end

  defp uuid_prefix?(id), do: id =~ ~r/^[0-9a-f-]+$/
  defp only([row]), do: row
  defp only(_rows), do: nil

  defp open_hold(root, target) do
    Item
    |> Ash.Query.filter(repo_root == ^root and target == ^target and is_nil(closed_at))
    |> Ash.read_one!()
  end

  defp last_decided(root, target) do
    Item
    |> Ash.Query.filter(repo_root == ^root and target == ^target and not is_nil(decision))
    |> Ash.Query.sort(decided_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
  end

  defp lock_item(id), do: lock(Item, id)

  defp lock(resource, id) do
    resource
    |> Ash.Query.filter(id == ^id)
    |> Ash.Query.lock(:for_update)
    |> Ash.read_one!()
  end

  defp ask_kind(ask), do: if(scr?(ask), do: "change_request", else: "ask")
  defp ask_addressee(ask), do: if(scr?(ask), do: "person", else: "orchestrator")
  defp scr?(ask), do: is_binary(ask) and String.starts_with?(ask, "change request filed:")

  defp short(id), do: String.slice(id, 0, 8)
  defp at(time), do: Calendar.strftime(time, "%Y-%m-%d %H:%M:%SZ")
end
