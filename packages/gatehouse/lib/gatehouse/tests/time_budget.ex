defmodule Gatehouse.Tests.TimeBudget do
  @moduledoc """
  The gate step `time_budget` (`testing/FR-1103`): each test file's median
  in the gate's recorded run (`Gatehouse.Tests.Store.durations/2`) against
  its budget (`Gatehouse.Tests.Speed.file_budget/2`, a `median:` row of its
  suite's `time.ceiling`, else two seconds) times 1.2. A file with a
  `slow.baseline` entry is exempt.

  A file over it that the diff selects is rerun alone once. Over again, at
  hand-back (`GATEHOUSE_HANDBACK=1`, which `Gatehouse.Handback` sets) and in
  enforcing mode (`GATEHOUSE_TIME_BUDGET=enforce`), the hand-back is refused
  with the `fix:` line of `time_budget.slower` and the refusal is counted in
  the friction ledger. Under it alone, it is a load effect and warns. A file
  the diff does not select, a run outside a hand-back, and the report mode
  (the default until the week of reports is measured) only report.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Base, Friction, Refusal}
  alias Gatehouse.Tests.{Closure, Speed, Store, TimeCeiling}

  @key "time_budget.slower"
  @margin 1.2

  @type file :: %{file: String.t(), ms: integer(), budget: integer(), rerun: integer() | nil}
  @type judged :: %{
          refused: [file()],
          would_refuse: [file()],
          load: [file()],
          over: [file()]
        }

  @doc "The step's mode from `env`: `:enforce` when `GATEHOUSE_TIME_BUDGET=enforce`, else `:report`."
  @spec mode(map()) :: :report | :enforce
  def mode(env), do: if(env["GATEHOUSE_TIME_BUDGET"] == "enforce", do: :enforce, else: :report)

  @doc "Whether `env` is a hand-back's gate: `GATEHOUSE_HANDBACK=1`."
  @spec handback?(map()) :: boolean()
  def handback?(env), do: env["GATEHOUSE_HANDBACK"] == "1"

  @doc "The step's outcome over the checkout at `root`."
  @spec step(Path.t(), [String.t()]) :: :ok | {:warned, String.t()} | {:error, String.t()}
  def step(root, _argv) do
    base = Base.ref(root)

    case Base.skip(root, base) do
      nil ->
        root
        |> judge(base: base)
        |> outcome(record: &Friction.record(root, "time_budget", &1))

      _on_base ->
        :ok
    end
  end

  @doc """
  The files over budget under `root`, sorted by kind. `durations:`
  (`%{path => ms}`, paths from `root`), `select:` (a function returning the
  test files the diff selects, called only at a hand-back; `selected:`, a
  list, wins over it), `rerun:` (`path -> ms`), `handback:` and `mode:`
  default to the durations store, the diff against `base:`, a `mix test` of
  the file alone, and the environment.
  """
  @spec judge(Path.t(), keyword()) :: judged()
  def judge(root, opts \\ []) do
    env = System.get_env()

    durations =
      Keyword.get_lazy(opts, :durations, fn -> Store.durations(Store.default(root), :plain) end)

    rerun = Keyword.get(opts, :rerun, &rerun(root, &1))
    refuses? = Keyword.get(opts, :handback, handback?(env))
    mode = Keyword.get(opts, :mode, mode(env))
    suites = TimeCeiling.suites(root)

    over =
      for {path, ms} <- Enum.sort(durations),
          is_integer(ms),
          suite = Enum.find(suites, &String.starts_with?(path, &1 <> "/")),
          file = String.replace_prefix(path, suite <> "/", ""),
          dir = Path.join(root, suite),
          not MapSet.member?(Speed.slow_baseline(dir), file),
          budget = Speed.file_budget(dir, file),
          ms > budget * @margin,
          do: %{file: path, ms: ms, budget: budget, rerun: nil}

    {mine, others} =
      if refuses?, do: split(over, selection(root, opts)), else: {[], over}

    mine = Enum.map(mine, &%{&1 | rerun: rerun.(&1.file)})

    {still, load} =
      Enum.split_with(mine, &(is_integer(&1.rerun) and &1.rerun > &1.budget * @margin))

    {refused, would} = if mode == :enforce, do: {still, []}, else: {[], still}

    %{refused: refused, would_refuse: would, load: load, over: others}
  end

  @doc """
  A judgement's step outcome: `{:error, text}` ending with the `fix:` line
  when a file is refused, after `record:` is given the refusal's friction
  row; else `{:warned, text}` listing every file over budget, or `:ok`.
  """
  @spec outcome(judged(), keyword()) :: :ok | {:warned, String.t()} | {:error, String.t()}
  def outcome(judged, opts) do
    record = Keyword.fetch!(opts, :record)

    notes =
      Enum.map(judged.would_refuse, &line(&1, "would refuse at hand-back in enforcing mode")) ++
        Enum.map(judged.load, &line(&1, "slow under load: under its budget when rerun alone")) ++
        Enum.map(
          judged.over,
          &line(
            &1,
            "over budget; reported, not refused: the diff does not select it or this is no hand-back"
          )
        )

    cond do
      judged.refused != [] ->
        record.(Refusal.friction(@key))

        text =
          Enum.map(judged.refused, &line(&1, "slower than its row, and again when rerun alone")) ++
            notes ++ [Refusal.fix(@key)]

        {:error, Enum.join(text, "\n")}

      notes != [] ->
        {:warned, Enum.join(notes, "\n")}

      true ->
        :ok
    end
  end

  defp line(file, what) do
    rerun = if file.rerun, do: ", #{file.rerun} ms alone", else: ""
    "#{file.file}: median #{file.ms} ms against a #{file.budget} ms budget#{rerun}; #{what}"
  end

  @doc "The ms of ExUnit's `Finished in N seconds` line in `output`, or nil."
  @spec finished_ms(String.t()) :: integer() | nil
  def finished_ms(output) do
    case Regex.run(~r/Finished in ([\d.]+) seconds/, output) do
      [_, seconds] -> round(String.to_float(normal(seconds)) * 1000)
      nil -> nil
    end
  end

  defp normal(seconds), do: if(String.contains?(seconds, "."), do: seconds, else: seconds <> ".0")

  defp split(over, selected), do: Enum.split_with(over, &MapSet.member?(selected, &1.file))

  defp selection(root, opts) do
    case Keyword.fetch(opts, :selected) do
      {:ok, list} -> MapSet.new(list)
      :error -> MapSet.new(Keyword.get(opts, :select, fn -> selected(root, opts[:base]) end).())
    end
  end

  # The test files the diff against `base` selects, the changed test files among them.
  defp selected(root, base) do
    base = base || Base.ref(root)

    case Base.changes(root, base) do
      {:ok, changes} ->
        changed = for {kind, path} <- changes, kind != :deleted, do: path
        tests = for {test, _cause} <- Closure.affected(root, changed), do: test
        Enum.uniq(tests ++ Enum.filter(changed, &String.ends_with?(&1, "_test.exs")))

      {:error, _} ->
        []
    end
  end

  # One `mix test` of `path` alone in its suite, timed by ExUnit's own line.
  defp rerun(root, path) do
    suite = Enum.find(TimeCeiling.suites(root), &String.starts_with?(path, &1 <> "/"))
    file = String.replace_prefix(path, suite <> "/", "")

    {output, _status} =
      System.cmd("mix", ["test", file],
        cd: Path.join(root, suite),
        env: [{"MIX_ENV", "test"}],
        stderr_to_stdout: true
      )

    finished_ms(output)
  end
end
