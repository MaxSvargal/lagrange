defmodule Lagrange.Loop.Strategist do
  @moduledoc """
  The strategist's pass (`coding-loop/FR-2057`, design D2 to D4).
  `triggers/2` reads the fleet rows for what is newer than the operator's
  last pass: a red base, an open `host_idle`, `drift:`, `directive:` or
  alert item, and a product whose newest ledger entry is older than one
  window. `wait/3` polls `fleet` until one shows or its time passes;
  `record/5` writes the pass's one `strategy_pass` ledger entry; `coach/3`
  sends one direction per cause two products hold (design D4) and per mistake shape seen twice (design D5, `coding-loop/FR-2058`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Fleet, Orchestrator, Waste}
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.Event

  @poll_ms 60_000
  @window_s 3600

  @doc """
  The triggers of `rows` newer than `last` (nil for no pass), each a map
  of `"trigger"`, `"product"`, `"at"` and `"what"`. Options: `:now` and
  `:window_s`, the window after which a silent ledger is a trigger.
  """
  @spec triggers([map()], DateTime.t() | nil, keyword()) :: [map()]
  def triggers(rows, last, opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    window = opts[:window_s] || @window_s

    for row <- rows,
        not Map.has_key?(row, "error"),
        found <- base(row) ++ items(row) ++ silent(row, now, window),
        newer?(found["at"], last),
        do: Map.put(found, "product", row["product"])
  end

  defp base(%{"base" => %{"state" => "red", "at" => at} = base}),
    do: [
      %{
        "trigger" => "red_base",
        "at" => at,
        "what" => "main #{String.slice(base["sha"] || "", 0, 12)} red"
      }
    ]

  defp base(_row), do: []

  defp items(%{"items" => items}) when is_list(items),
    do: for(i <- items, do: Map.take(i, ~w(trigger at)) |> Map.put("what", i["key"]))

  defp items(_row), do: []

  defp silent(%{"ledger_at" => at}, now, window) when is_binary(at) do
    with {:ok, newest, _} <- DateTime.from_iso8601(at),
         due = DateTime.add(newest, window),
         false <- DateTime.after?(due, now) do
      [
        %{
          "trigger" => "silent",
          "at" => DateTime.to_iso8601(due),
          "what" => "no ledger entry since #{at}"
        }
      ]
    else
      _ -> []
    end
  end

  defp silent(_row, _now, _window), do: []

  defp newer?(_at, nil), do: true

  defp newer?(at, last) do
    case DateTime.from_iso8601(to_string(at)) do
      {:ok, at, _} -> DateTime.after?(at, last)
      _ -> false
    end
  end

  @doc "The time of `operator`'s newest `strategy_pass` entry in `root`, nil for none."
  @spec last(Path.t(), String.t()) :: DateTime.t() | nil
  def last(root, operator) do
    root
    |> Orchestrator.list(kind: "strategy_pass")
    |> Enum.filter(&(&1.data["operator"] == operator))
    |> Enum.map(& &1.inserted_at)
    |> Enum.max(DateTime, fn -> nil end)
  end

  @doc """
  Polls the fleet rows of `operator` every 60 s until a trigger newer than
  the last pass shows or `seconds:` (default 3600) pass; the triggers and
  the seconds waited. `runner:` is the fleet runner, `sleep:` and `clock:`
  replace `Process.sleep/1` and `DateTime.utc_now/0`.
  """
  @spec wait(Path.t(), String.t(), keyword()) ::
          {:ok, [map()], non_neg_integer()} | {:error, String.t()}
  def wait(root, operator, opts \\ []) do
    clock = opts[:clock] || (&DateTime.utc_now/0)

    poll(%{
      read: fn -> Fleet.rows(root, operator: operator, runner: opts[:runner]) end,
      last: last(root, operator),
      clock: clock,
      sleep: opts[:sleep] || (&Process.sleep/1),
      start: clock.(),
      seconds: opts[:seconds] || 3600,
      window_s: opts[:window_s]
    })
  end

  defp poll(state) do
    now = state.clock.()
    elapsed = DateTime.diff(now, state.start)

    with {:ok, rows} <- state.read.() do
      case triggers(rows, state.last, now: now, window_s: state.window_s) do
        [] when elapsed < state.seconds ->
          state.sleep.(@poll_ms)
          poll(state)

        found ->
          {:ok, found, elapsed}
      end
    end
  end

  @doc "`strategist wait`'s line for one trigger."
  @spec line(map(), non_neg_integer()) :: String.t()
  def line(t, elapsed),
    do: "#{t["trigger"]} #{t["product"]}: #{t["what"]} at #{t["at"]} (after #{elapsed} s)"

  @doc """
  Writes `operator`'s `strategy_pass` entry keyed `strategy_pass:OPERATOR:AT`
  with its trigger, the records it read and the acts it took; refused with
  no trigger or no read.
  """
  @spec record(Path.t(), String.t(), String.t() | nil, [String.t()], [String.t()], keyword()) ::
          {:ok, struct()} | {:error, String.t()}
  def record(root, operator, trigger, read, did, opts \\ [])

  def record(_root, _operator, trigger, _read, _did, _opts) when trigger in [nil, ""],
    do: {:error, "--trigger names what woke the pass"}

  def record(_root, _operator, _trigger, [], _did, _opts),
    do: {:error, "--read names the records the pass read"}

  def record(root, operator, trigger, read, did, opts) do
    at = DateTime.to_iso8601(opts[:now] || DateTime.utc_now())
    text = "pass of #{operator} on #{trigger}: read #{length(read)}, did #{length(did)}"

    Orchestrator.put(root, "strategy_pass", "strategy_pass:#{operator}:#{at}", text,
      data: %{"operator" => operator, "trigger" => trigger, "read" => read, "did" => did}
    )
  end

  @doc """
  The causes of `rows` held open in two or more products, each a map of
  `"cause"`, `"products"` and `"owner"`: the product whose item opened
  first, ties by name (design D4).
  """
  @spec shared([map()]) :: [map()]
  def shared(rows) do
    held =
      for row <- rows,
          not Map.has_key?(row, "error"),
          %{"cause" => cause, "at" => at} <- List.wrap(row["items"]),
          is_binary(cause),
          do: {cause, at, row["product"]}

    for {cause, items} <- Enum.group_by(held, &elem(&1, 0)),
        products = items |> Enum.map(&elem(&1, 2)) |> Enum.uniq() |> Enum.sort(),
        length(products) > 1 do
      {_, _, owner} = Enum.min_by(items, fn {_, at, product} -> {at, product} end)
      %{"cause" => cause, "products" => products, "owner" => owner}
    end
    |> Enum.sort_by(& &1["cause"])
  end

  @doc """
  The mistake shapes of `rows` seen twice, in one product or across two:
  each a map of `"shape"` and `"products"`, the products holding it.
  """
  @spec mistakes([map()]) :: [map()]
  def mistakes(rows) do
    held =
      for row <- rows,
          not Map.has_key?(row, "error"),
          %{"shape" => shape, "count" => count} <- List.wrap(row["mistakes"]),
          do: {shape, row["product"], count}

    for {shape, entries} <- Enum.group_by(held, &elem(&1, 0)),
        Enum.sum_by(entries, &elem(&1, 2)) >= 2 do
      %{
        "shape" => shape,
        "products" => entries |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> Enum.sort()
      }
    end
    |> Enum.sort_by(& &1["shape"])
  end

  @doc """
  Sends each orchestrator holding a shared cause of `operator`'s products
  one direction naming its owner, signed `--tool strategist`, and records
  a `coach` event per cause and product so a later pass sends none.
  `runner:` is the fleet runner, `sender:` a `(row, attrs) -> result` in
  place of `direction send` over ssh. The causes and products sent.
  """
  @spec coach(Path.t(), String.t(), keyword()) :: {:ok, [map()]} | {:error, String.t()}
  def coach(root, operator, opts \\ []) do
    repo = Repository.name(root)
    now = opts[:now] || DateTime.utc_now()

    with {:ok, rows} <- Fleet.rows(root, operator: operator, runner: opts[:runner]) do
      ctx = %{
        sender: opts[:sender] || (&send_remote(root, &1, &2)),
        repo: repo,
        operator: operator,
        by_product: Map.new(rows, &{&1["product"], &1}),
        coached:
          for(
            e <- coach_events(repo),
            into: MapSet.new(),
            do: {e.change, e.data["product"], e.data["week"]}
          ),
        week: Waste.iso_week(now),
        now: now,
        drafts: Path.join(root, "openspec/changes")
      }

      {:ok, coach_causes(shared(rows), ctx) ++ coach_mistakes(mistakes(rows), ctx)}
    end
  end

  defp coach_causes(causes, ctx) do
    for s <- causes,
        product <- s["products"],
        not MapSet.member?(ctx.coached, {"cause:" <> s["cause"], product, nil}),
        sent?(ctx.sender.(ctx.by_product[product], direction(s, ctx.operator))) do
      record!(ctx, "cause:" <> s["cause"], %{"product" => product, "owner" => s["owner"]})
      %{"cause" => s["cause"], "product" => product, "owner" => s["owner"]}
    end
  end

  defp coach_mistakes(shapes, ctx) do
    for m <- shapes, sent = coach_shape(m, ctx), sent != [], entry <- sent, do: entry
  end

  defp coach_shape(%{"shape" => shape, "products" => products}, ctx) do
    sent =
      for product <- products,
          not MapSet.member?(ctx.coached, {"shape:" <> shape, product, ctx.week}),
          sent?(
            ctx.sender.(ctx.by_product[product], lesson_direction(shape, products, ctx.operator))
          ) do
        record!(ctx, "shape:" <> shape, %{"product" => product, "week" => ctx.week})
        %{"cause" => "shape:" <> shape, "product" => product, "owner" => nil}
      end

    if sent != [] do
      line =
        "- #{ctx.week}: `#{shape}` seen in #{Enum.join(products, ", ")} (strategist coach).\n"

      why = "The strategist saw the mistake `#{shape}` twice in #{Enum.join(products, ", ")}.\n"

      Waste.open_or_extend(
        Path.join(ctx.drafts, "encode-" <> shape),
        line,
        ctx.now,
        why,
        "the strategist's coach pass (`coding-loop/FR-2058`)"
      )
    end

    sent
  end

  defp record!(ctx, change, data),
    do:
      Ash.create!(Event, %{repo_root: ctx.repo, change: change, kind: "coach", data: data},
        action: :record
      )

  defp lesson_direction(shape, products, operator),
    do: %{
      decision: "mix lagrange.lessons add #{shape} --source review --cost 10",
      reason: "#{shape} showed twice in #{Enum.join(products, ", ")}",
      done: "the lesson row of #{shape} is in openspec/lessons.tsv",
      evidence: "the lesson row of #{shape}",
      metric: "lesson_repeats",
      source: "shape:" <> shape,
      tool: "strategist",
      operator: operator
    }

  defp direction(s, operator),
    do: %{
      decision:
        "#{s["owner"]} owns #{s["cause"]}; the other orchestrators leave it to #{s["owner"]}",
      reason: "#{s["cause"]} is open in #{Enum.join(s["products"], ", ")}",
      done: "the #{s["cause"]} item of #{s["owner"]} is closed",
      evidence: "the closed item of #{s["cause"]} in #{s["owner"]}",
      metric: "open_items_per_cause",
      source: "cause:" <> s["cause"],
      tool: "strategist",
      operator: operator
    }

  defp sent?({:ok, _}), do: true
  defp sent?(_), do: false

  defp send_remote(root, row, attrs) do
    flags = for {k, v} <- attrs, v != nil, do: ["--#{k}", to_string(v)]
    Fleet.remote(root, row, ["direction", "send" | List.flatten(flags)])
  end

  defp coach_events(repo) do
    Event
    |> Ash.Query.filter(repo_root == ^repo and kind == "coach")
    |> Ash.read!()
  end
end
