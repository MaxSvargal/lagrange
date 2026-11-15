defmodule Lagrange.Loop.VerdictReact do
  @moduledoc """
  The reactor of the host's verdict stream (`coding-loop/FR-355`): each
  pass classifies the rows not yet classified (`Lagrange.Loop.VerdictClass`)
  and acts on each classified row once, by its class:

    * `load`: reruns the failed steps of that commit, once, through the
      heavy-run queue; a green rerun is written to the flake ledger with
      the steps, the load and the first run's id;
    * `env`: holds every start of the repository, opens an inbox item
      naming the missing input and its repair, and reruns the run once the
      hold is lifted;
    * `lost`: reruns the run once;
    * `code`: opens one inbox item for the orchestrator per commit and gate,
      listing the failed steps and logs of every red row of them, and
      starts one fix lane for that commit and gate unless one is open
      (design D7).

  An action is recorded in the reactor's state file only after it
  started, so an action that fails leaves its row for the next pass. The
  state file (default: the stream's path with `.react`) holds the acted
  keys, the `env` holds waiting to be lifted and the fix lanes started.

  The queue, the lane starter and the ledger are injected: `opts[:queue]`
  takes a request map (`repo`, `commit`, `gate`, `steps` or `nil` for the
  whole run, `rerun_of`) and returns `:ok` or `{:error, reason}`;
  `opts[:lanes]` takes `%{key, commit, gate, item, reason}` the same way;
  `opts[:ledger]` takes the flake rows of one green rerun. By default the
  queue and the lane starter are the commands `LAGRANGE_REACT_QUEUE` and
  `LAGRANGE_REACT_LANE` name, and the ledger is the flake ledger
  (`testing/FR-1083`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Inbox, VerdictClass, Verdicts}
  alias Lagrange.Loop.Store.Hold

  @by "lagrange-react"

  @type result :: {String.t(), String.t()} | {String.t(), {:error, term()}}

  @doc """
  One pass over the stream at `opts[:stream]` (default `Verdicts.path/0`)
  for the repository at `opts[:root]`; each action taken or failed, as
  `{key, what}` or `{key, {:error, reason}}`.
  """
  @spec pass(keyword()) :: [result()]
  def pass(opts) do
    root = Keyword.fetch!(opts, :root)
    path = opts[:stream] || Verdicts.path()
    state_path = opts[:state] || path <> ".react"
    VerdictClass.classify_new(path, Keyword.take(opts, [:failures, :turns]))
    rows = Verdicts.read(path)
    ctx = %{root: root, rows: rows, opts: opts, state_path: state_path}

    {state, results} =
      Enum.reduce(rows, {state(state_path), []}, fn row, {state, results} ->
        with {key, act} <- action(row, rows),
             false <- Map.has_key?(state["acted"], key) do
          record(act.(ctx, state), key, ctx, state, results)
        else
          _ -> {state, results}
        end
      end)

    {_state, results} = lifted(ctx, state, results)
    Enum.reverse(results)
  end

  # The key and the action of a row the reactor acts on, else nil.
  defp action(%{"row" => "classified", "class" => class} = c, _rows),
    do: {c["id"], &act(class, c, &1, &2)}

  defp action(%{"row" => "verdict", "status" => "green", "rerun_of" => of} = row, rows)
       when is_binary(of) and of != "" do
    if load = Enum.find(rows, &(&1["row"] == "classified" and &1["of"] == of)),
      do: if(load["class"] == "load", do: {row["id"] <> "/flake", &flake(load, row, &1, &2)})
  end

  defp action(_row, _rows), do: nil

  defp record({:ok, what, state}, key, ctx, _old, results) do
    state = Map.put(state, "acted", Map.put(state["acted"], key, what))
    save!(ctx.state_path, state)
    {state, [{key, what} | results]}
  end

  defp record({:error, reason}, key, _ctx, state, results),
    do: {state, [{key, {:error, reason}} | results]}

  defp act("load", c, ctx, state) do
    with :ok <- queue(ctx, c, c["failed"]),
         do: {:ok, "queued #{Enum.join(c["failed"], ", ")} on #{c["commit"]}", state}
  end

  defp act("lost", c, ctx, state) do
    with :ok <- queue(ctx, c, nil),
         do: {:ok, "queued #{c["gate"]} on #{c["commit"]} again", state}
  end

  defp act("env", c, ctx, state) do
    hold =
      Ash.create!(
        Hold,
        %{
          repo_root: ctx.root,
          target: "all",
          reason: "env: #{c["gate"]} on #{c["commit"]} lacks an input: #{c["evidence"]}",
          by: @by,
          lifts: "repair"
        },
        action: :place
      )

    Inbox.alert(ctx.root, ctx.opts[:config], %{
      kind: "env_red",
      addressee: "orchestrator",
      key: "verdict-env:" <> c["of"],
      reason:
        "#{c["gate"]} on #{c["commit"]} could not run: #{c["evidence"]}. Starts are held until " <>
          "the input is repaired; `mix lagrange.loop resume` lifts the hold and the run is queued again.",
      evidence: c["log"],
      data: %{"commit" => c["commit"], "gate" => c["gate"], "row" => c["of"], "hold" => hold.id}
    })

    {:ok, "held #{ctx.root}",
     Map.put(state, "waiting", Map.put(state["waiting"], c["id"], hold.id))}
  end

  defp act("code", c, ctx, state) do
    key = "verdict:#{c["commit"]}:#{c["gate"]}"
    reason = code_reason(ctx.rows, c)

    item =
      Inbox.alert(ctx.root, ctx.opts[:config], %{
        kind: "red_verdict",
        addressee: "orchestrator",
        key: key,
        reason: reason,
        evidence: c["log"],
        data: %{"commit" => c["commit"], "gate" => c["gate"], "row" => c["of"]}
      })

    :ok = Inbox.revise(ctx.root, key, reason)

    if lane_open?(ctx.root, state, key) do
      {:ok, "listed on #{key}", state}
    else
      request = %{key: key, commit: c["commit"], gate: c["gate"], item: item, reason: reason}

      with :ok <- lanes(ctx).(request),
           do:
             {:ok, "opened #{key} and started its fix lane",
              Map.put(state, "lanes", Map.put(state["lanes"], key, c["of"]))}
    end
  end

  defp flake(load, row, ctx, state) do
    flakes =
      for step <- load["failed"] || [],
          do: %{
            "step" => step,
            "gate" => load["gate"],
            "commit" => load["commit"],
            "load" => load["load"],
            "first_run" => load["of"],
            "rerun" => row["id"]
          }

    with :ok <- ledger(ctx).(flakes), do: {:ok, "flake #{Enum.join(load["failed"], ", ")}", state}
  end

  # Holds placed for `env` rows that were lifted since: the run is queued again.
  defp lifted(ctx, state, results) do
    Enum.reduce(state["waiting"], {state, results}, fn {id, hold}, {state, results} ->
      c = Enum.find(ctx.rows, &(&1["id"] == id))

      with %Hold{lifted_at: %DateTime{}} <- Ash.get!(Hold, hold, error?: false),
           %{} <- c,
           :ok <- queue(ctx, c, nil) do
        Inbox.close(ctx.root, "verdict-env:" <> c["of"])

        state =
          state
          |> Map.put("waiting", Map.delete(state["waiting"], id))
          |> Map.put("acted", Map.put(state["acted"], id <> "/lifted", "queued again"))

        save!(ctx.state_path, state)
        {state, [{id <> "/lifted", "queued #{c["gate"]} on #{c["commit"]} again"} | results]}
      else
        {:error, reason} -> {state, [{id <> "/lifted", {:error, reason}} | results]}
        _ -> {state, results}
      end
    end)
  end

  defp code_reason(rows, c) do
    reds =
      Enum.filter(
        rows,
        &(&1["row"] == "classified" and &1["class"] == "code" and &1["commit"] == c["commit"] and
            &1["gate"] == c["gate"])
      )

    steps = reds |> Enum.flat_map(&(&1["failed"] || [])) |> Enum.uniq()
    logs = reds |> Enum.map(& &1["log"]) |> Enum.reject(&is_nil/1) |> Enum.uniq()

    "#{c["gate"]} red on #{c["commit"]}: failed #{Enum.join(steps, ", ")}; " <>
      "#{length(reds)} red run(s); log #{Enum.join(logs, ", ")}; #{c["evidence"]}"
  end

  # A lane started for `key` stays open while its item is.
  defp lane_open?(root, state, key),
    do: Map.has_key?(state["lanes"], key) and Enum.any?(Inbox.items(root), &(&1.key == key))

  defp queue(ctx, c, steps) do
    request = %{
      repo: c["repo"],
      commit: c["commit"],
      gate: c["gate"],
      steps: steps,
      rerun_of: c["of"]
    }

    (ctx.opts[:queue] || (&enqueue/1)).(request)
  end

  defp lanes(ctx), do: ctx.opts[:lanes] || (&command_lane/1)
  defp ledger(ctx), do: ctx.opts[:ledger] || (&flake_ledger(ctx.root, &1))

  @doc """
  Queues a rerun on the host's heavy-run queue, the command
  `LAGRANGE_REACT_QUEUE` names: `request` holds `gate`, `commit`,
  `rerun_of` and `steps` (`nil` for the whole run).
  """
  @spec enqueue(map()) :: :ok | {:error, term()}
  def enqueue(r) do
    command(
      "LAGRANGE_REACT_QUEUE",
      [r.gate, r.commit, r.rerun_of | r.steps || []],
      "no heavy-run queue on this host"
    )
  end

  defp command_lane(r) do
    command(
      "LAGRANGE_REACT_LANE",
      [r.key, r.commit, r.gate, r.item.id],
      "no lane starter on this host"
    )
  end

  defp command(var, args, missing) do
    case Lagrange.Env.get(var) do
      cmd when cmd in [nil, ""] ->
        {:error, "#{missing}: #{var} is unset"}

      cmd ->
        case System.cmd(cmd, args, stderr_to_stdout: true) do
          {_, 0} -> :ok
          {out, status} -> {:error, "#{cmd} exited #{status}: #{String.slice(out, -500, 500)}"}
        end
    end
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp flake_ledger(root, flakes) do
    rows =
      Enum.map(flakes, fn f ->
        {"step/#{f["gate"]}/#{f["step"]}",
         %{
           "commit" => f["commit"],
           "load" => to_string(f["load"]),
           "first_run" => Gatehouse.Events.key(f["first_run"])
         }}
      end)

    Gatehouse.Tests.Flake.record(root, @by, rows)
  end

  @doc """
  The reactor's state at `path`: `acted` (key to what was done),
  `waiting` (an `env` row's id to its hold), `lanes` (a fix lane's key to
  the row that started it), and the keys the alarm keeps there.
  """
  @spec state(Path.t()) :: map()
  def state(path) do
    blank = %{"acted" => %{}, "waiting" => %{}, "lanes" => %{}}

    with {:ok, text} <- File.read(path),
         {:ok, %{} = s} <- JSON.decode(text) do
      Map.merge(blank, s)
    else
      _ -> blank
    end
  end

  @doc "Writes `state` to `path` whole, through a rename."
  @spec save!(Path.t(), map()) :: :ok
  def save!(path, state) do
    tmp = path <> ".tmp"
    File.mkdir_p!(Path.dirname(path))
    File.write!(tmp, JSON.encode!(state))
    File.rename!(tmp, path)
  end

  @doc """
  Whether work on the repository at `root` is under way by `state` and the
  stream's `rows`: a fix lane open, or a rerun queued whose row has not
  landed.
  """
  @spec working?(Path.t(), [map()], map()) :: boolean()
  def working?(root, rows, state) do
    rerun = MapSet.new(Verdicts.finished(rows), & &1["rerun_of"])

    queued? =
      Enum.any?(rows, fn r ->
        r["row"] == "classified" and not MapSet.member?(rerun, r["of"]) and
          ((r["class"] in ["load", "lost"] and Map.has_key?(state["acted"], r["id"])) or
             (r["class"] == "env" and Map.has_key?(state["acted"], r["id"] <> "/lifted")))
      end)

    open = MapSet.new(Inbox.items(root), & &1.key)
    queued? or Enum.any?(Map.keys(state["lanes"]), &MapSet.member?(open, &1))
  end
end
