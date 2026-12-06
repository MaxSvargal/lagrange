defmodule Lagrange.Loop.Strategist do
  @moduledoc """
  The strategist's pass (`coding-loop/FR-2057`, design D2 and D3).
  `triggers/2` reads the fleet rows for what is newer than the operator's
  last pass: a red base, an open `host_idle`, `drift:`, `directive:` or
  alert item, and a product whose newest ledger entry is older than one
  window. `wait/3` polls `fleet` until one shows or its time passes;
  `record/5` writes the pass's one `strategy_pass` ledger entry.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Fleet, Orchestrator}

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
end
