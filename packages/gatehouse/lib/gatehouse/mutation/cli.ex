defmodule Gatehouse.Mutation.CLI do
  @moduledoc """
  `mix gatehouse.mutate` (`verification/FR-020`): parses flags, runs or
  plans, prints survivors and counts, and hands the run to the project's
  recorder when a recorder flag is given. With `--require-score`, an empty plan skips and
  a nonempty plan needs a fresh report with a numeric score. There is no
  minimum score.

      mix gatehouse.mutate [--base REF] [--module M] [--file PATH] [--function M.f/n]
                           [--timeout MS] [--baseline-timeout MS] [--jobs N]
                           [--report | --report-to PATH] [--require-score | --dry-run]
                           [--record TARGET [--mutant ID]]
                           [--accept TARGET --mutant ID --reason TEXT]
                           [--to-task TARGET]
  """

  alias Gatehouse.Mutation.Report

  @switches [
    base: :string,
    module: :keep,
    file: :keep,
    function: :keep,
    timeout: :integer,
    baseline_timeout: :integer,
    jobs: :integer,
    report: :boolean,
    require_score: :boolean,
    report_to: :string,
    record: :string,
    mutant: :string,
    accept: :string,
    reason: :string,
    to_task: :string,
    dry_run: :boolean
  ]

  @recorder_flags [:record, :accept, :mutant, :reason, :to_task]
  @outcomes ~w(killed timeout survived uncovered invalid not_run)a

  def main(argv, root \\ File.cwd!()) do
    case OptionParser.parse(argv, strict: @switches) do
      {parsed, [], []} -> parsed |> validate!(root) |> execute(root)
      {_, rest, invalid} -> usage!("unknown arguments: #{inspect(rest ++ invalid)}")
    end
  end

  defp validate!(parsed, root) do
    if parsed[:require_score] && parsed[:dry_run],
      do: usage!("--require-score cannot be used with --dry-run")

    asked = Keyword.take(parsed, @recorder_flags)
    recorder = if asked != [], do: Gatehouse.Mutation.settings(root)[:recorder]

    if recorder && Code.ensure_loaded?(recorder) && function_exported?(recorder, :validate, 1) do
      with {:error, message} <- recorder.validate(asked), do: usage!(message)
    end

    parsed
  end

  defp usage!(message), do: Mix.raise("mix gatehouse.mutate: #{message}\n\n" <> @moduledoc)

  defp execute(parsed, root) do
    opts = run_opts(parsed)

    if parsed[:dry_run] do
      mutants = Gatehouse.Mutation.plan(root, opts)
      Enum.each(mutants, &info(Gatehouse.Mutation.format(&1)))

      graph =
        if mutants != [], do: Gatehouse.Tests.Closure.build(root, Keyword.take(opts, [:ports]))

      for file <- mutants |> Enum.map(& &1.file) |> Enum.uniq() do
        tests = Gatehouse.Tests.Closure.affected_in(graph, [file])
        info("#{file}: #{length(tests)} test files load it")
      end

      info(if mutants == [], do: "nothing in scope", else: "#{length(mutants)} mutants planned")
    else
      mutants = Gatehouse.Mutation.run(root, opts)

      if parsed[:require_score] && mutants == [] do
        info("skipped: nothing in scope")
      else
        report(mutants)
        record(parsed, root, mutants)
      end
    end
  end

  defp run_opts(parsed) do
    named =
      for {key, value} <- parsed, key in [:module, :file, :function], do: {key, value}

    report =
      cond do
        parsed[:report_to] -> [report: parsed[:report_to]]
        parsed[:report] -> [report: true]
        true -> []
      end

    named ++
      Keyword.take(parsed, [:base, :timeout, :baseline_timeout, :jobs, :require_score]) ++ report
  end

  defp report([]), do: info("nothing in scope")

  defp report(mutants) do
    survivors = Gatehouse.Mutation.survivors(mutants)
    Enum.each(survivors, &info(Gatehouse.Mutation.format(&1)))

    mutants
    |> Enum.filter(&(&1.outcome == :not_run))
    |> Enum.uniq_by(&{&1.file, &1.log})
    |> Enum.each(&info("not run: #{&1.file}: #{&1.log}"))

    counts =
      for outcome <- @outcomes,
          n = Enum.count(mutants, &(&1.outcome == outcome)),
          n > 0,
          do: "#{n} #{outcome}"

    info("#{length(mutants)} mutants: " <> Enum.join(counts, ", "))
  end

  defp record(parsed, root, mutants) do
    asked = Keyword.take(parsed, @recorder_flags)

    if asked != [] do
      case Gatehouse.Mutation.settings(root)[:recorder] do
        nil ->
          usage!(
            "#{Enum.map_join(Keyword.keys(asked), ", ", &flag/1)} needs `mutation: [recorder: ...]`"
          )

        recorder ->
          :ok = recorder.record(Report.new(root, mutants, run_opts(parsed)), asked)
      end
    end

    :ok
  end

  defp flag(key), do: "--" <> String.replace(Atom.to_string(key), "_", "-")

  defp info(text), do: Mix.shell().info(text)
end
