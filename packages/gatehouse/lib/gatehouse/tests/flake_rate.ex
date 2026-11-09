defmodule Gatehouse.Tests.FlakeRate do
  @moduledoc """
  The flake rate (`testing/FR-1085`, design D4, D6 and D7). The recorder
  counts each test's runs per week in `<prefix>-runs` beside the pass
  store, one file per test key and week; a test is flaky with
  `min_events` `flake` events in the last `days`, or a rate of `rate` or
  more over at least `min_runs` runs in them (`tests: [flake:]`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.Events
  alias Gatehouse.Tests.{Flake, Settings, Store}

  @test_line ~r/^\s*test\s+"((?:[^"\\]|\\.)*)"/
  @key ~r/\A([^\/]+)\/(.+):[0-9a-f]{12}\z/

  @doc "Adds each `{test key, n}` of `counts` to the runs of `date`'s week beside `store`."
  @spec record_runs(Path.t(), %{String.t() => pos_integer()}, Date.t()) :: :ok
  def record_runs(store, counts, date) do
    week = date |> Date.beginning_of_week() |> Date.to_iso8601()
    dir = Store.beside(store, "runs")
    if counts != %{}, do: File.mkdir_p!(dir)

    for {test, n} <- counts do
      name = :sha256 |> :crypto.hash("#{week}:#{test}") |> Base.encode16(case: :lower)
      path = Path.join(dir, name)
      {_week, _test, had} = read_count(path) || {week, test, 0}
      tmp = Path.join(dir, ".#{name}.#{System.unique_integer([:positive])}")
      File.write!(tmp, :erlang.term_to_binary({week, test, had + n}))
      File.rename!(tmp, path)
    end

    :ok
  end

  @doc "`%{test key => runs}` over the weeks beside `store` that end on or after `since`."
  @spec runs(Path.t(), Date.t()) :: %{String.t() => non_neg_integer()}
  def runs(store, since) do
    dir = Store.beside(store, "runs")

    case File.ls(dir) do
      {:ok, names} ->
        for name <- names,
            not String.starts_with?(name, "."),
            {week, test, n} <- [read_count(Path.join(dir, name))],
            Date.compare(Date.add(Date.from_iso8601!(week), 6), since) != :lt,
            reduce: %{},
            do: (acc -> Map.update(acc, test, n, &(&1 + n)))

      {:error, _} ->
        %{}
    end
  end

  defp read_count(path) do
    with {:ok, binary} <- File.read(path),
         {week, test, n} when is_binary(week) and is_binary(test) and is_integer(n) <-
           :erlang.binary_to_term(binary, [:safe]) do
      {week, test, n}
    else
      _ -> nil
    end
  rescue
    ArgumentError -> nil
  end

  @doc """
  The flaky tests of the checkout at `root` on `today`, each
  `%{test:, events:, runs:}` over the window; `opts` override the
  `tests: [flake:]` settings.
  """
  @spec flaky(Path.t(), Date.t(), keyword()) :: [map()]
  def flaky(root, today, opts \\ []) do
    s = Keyword.merge(Settings.get(root).flake, opts)
    since = Date.add(today, -s[:days])

    events =
      for %{"kind" => "flake", "at" => at, "data" => %{"test" => test}} <- Events.read(root),
          {:ok, time, _} <- [DateTime.from_iso8601(at)],
          Date.compare(DateTime.to_date(time), since) != :lt,
          do: test

    runs = runs(Store.default(root), since)

    for {test, n} <- Enum.sort(Enum.frequencies(events)),
        r = Map.get(runs, test, 0),
        n >= s[:min_events] or (r >= s[:min_runs] and n / r >= s[:rate]),
        do: %{test: test, events: n, runs: r}
  end

  @doc """
  `mix gatehouse.flake.rate [--days N]`: prints each flaky test of the
  checkout at `root` on `today`, with its name read from its test file,
  and returns them.
  """
  @spec main(Path.t(), [String.t()], Date.t()) :: [map()]
  def main(root, args, today \\ Date.utc_today()) do
    {opts, _, _} = OptionParser.parse(args, strict: [days: :integer])
    days = opts[:days] || Settings.get(root).flake[:days]
    flaky = flaky(root, today, days: days)

    for %{test: test, events: n, runs: r} <- flaky do
      rate = if r > 0, do: "#{Float.round(100 * n / r, 1)}% of #{r} runs", else: "no runs counted"
      name = with name when is_binary(name) <- name(root, test), do: " #{inspect(name)}"
      Mix.shell().info("flake: #{test}#{name} #{n} flake(s) in #{days} days, #{rate}")
    end

    if flaky == [], do: Mix.shell().info("flake rate: no flaky test in #{days} days")
    flaky
  end

  # The test's name: the app is a directory of a tracked `mix.exs`, or the
  # checkout, named or hashed, the file the key's path or its `~` hash
  # names, and the test the one whose full name gives the key.
  defp name(root, key) do
    with [_, app, path] <- Regex.run(@key, key),
         {out, 0} <- System.cmd("git", ["ls-files", "--", "mix.exs", "*/mix.exs"], cd: root),
         dirs = [root | Enum.map(String.split(out, "\n", trim: true), &Path.dirname/1)],
         {dir, file} <-
           Enum.find_value(dirs, fn dir ->
             dir = Path.expand(dir, root)
             file = Flake.app?(dir, app) and Flake.file(dir, path)
             file && {dir, file}
           end) do
      file
      |> File.read!()
      |> String.split("\n")
      |> Enum.with_index(1)
      |> Enum.find_value(fn {text, n} ->
        with [_, name] <- Regex.run(@test_line, text),
             true <- Flake.key(dir, file, Flake.full_name(file, n, name)) == key,
             do: name,
             else: (_ -> nil)
      end)
    else
      _ -> nil
    end
  end
end
