defmodule Ops.Mutation.CLI do
  @moduledoc """
  `mix mutate` (`verification/FR-020`): parses flags, runs or plans, prints
  survivors and counts, and writes records. Exits non-zero only on a usage
  error; a survivor is not one.

      mix mutate [--base REF] [--module M] [--file PATH] [--function M.f/n]
                 [--timeout MS] [--baseline-timeout MS] [--jobs N] [--report | --report-to PATH] [--dry-run]
                 [--record CHANGE/TASK [--mutant ID]]
                 [--accept CHANGE/TASK --mutant ID --reason TEXT]
                 [--to-task CHANGE]
  """

  alias Ops.Mutation.Record

  @switches [
    base: :string,
    module: :keep,
    file: :keep,
    function: :keep,
    timeout: :integer,
    baseline_timeout: :integer,
    jobs: :integer,
    report: :boolean,
    report_to: :string,
    record: :string,
    mutant: :string,
    accept: :string,
    reason: :string,
    to_task: :string,
    dry_run: :boolean
  ]

  @outcomes ~w(killed timeout survived uncovered invalid not_run)a

  def main(argv, root \\ File.cwd!()) do
    case OptionParser.parse(argv, strict: @switches) do
      {parsed, [], []} -> parsed |> validate!() |> execute(root)
      {_, rest, invalid} -> usage!("unknown arguments: #{inspect(rest ++ invalid)}")
    end
  end

  defp validate!(parsed) do
    if parsed[:accept] && !(parsed[:mutant] && parsed[:reason]),
      do: usage!("--accept needs --mutant and --reason")

    for flag <- [:record, :accept],
        target = parsed[flag],
        !String.contains?(target, "/"),
        do: usage!("--#{flag} takes CHANGE/TASK, got #{inspect(target)}")

    parsed
  end

  defp usage!(message), do: Mix.raise("mix mutate: #{message}\n\n" <> @moduledoc)

  defp execute(parsed, root) do
    opts = run_opts(parsed)

    if parsed[:dry_run] do
      mutants = Ops.Mutation.plan(root, opts)
      Enum.each(mutants, &info(Ops.Mutation.format(&1)))
      graph = if mutants != [], do: Ops.TestClosure.build(root)

      for file <- mutants |> Enum.map(& &1.file) |> Enum.uniq() do
        tests = Ops.TestClosure.affected_in(graph, [file])
        info("#{file}: #{length(tests)} test files load it")
      end

      info(if mutants == [], do: "nothing in scope", else: "#{length(mutants)} mutants planned")
    else
      mutants = Ops.Mutation.run(root, opts)
      report(mutants)
      record(parsed, root, mutants)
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
      Keyword.take(parsed, [:base, :timeout, :baseline_timeout, :jobs]) ++ report
  end

  defp report([]), do: info("nothing in scope")

  defp report(mutants) do
    survivors = Ops.Mutation.survivors(mutants)
    Enum.each(survivors, &info(Ops.Mutation.format(&1)))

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
    if target = parsed[:record] do
      {path, task} = target!(root, target)

      chosen =
        if id = parsed[:mutant],
          do: Enum.find(mutants, &(&1.id == id)),
          else:
            mutants
            |> Enum.filter(&(&1.outcome == :killed and &1.caught_by))
            |> Enum.sort_by(&{&1.file, &1.line})
            |> List.first()

      result = if chosen, do: Record.write(path, task, chosen), else: {:error, :not_killed}
      say("record #{target}", result)
    end

    if target = parsed[:accept] do
      {path, task} = target!(root, target)
      chosen = Enum.find(mutants, &(&1.id == parsed[:mutant]))

      result =
        if chosen,
          do: Record.accept(path, task, chosen, parsed[:reason]),
          else: {:error, :no_mutant}

      say("accept #{target}", result)
    end

    if change = parsed[:to_task] do
      path = Path.join([root, "openspec/changes", change, "tasks.md"])

      for m <- mutants, m.outcome == :survived do
        {:ok, id} = Record.to_task(path, m)
        info("#{change}: task #{id} for #{m.id}")
      end
    end

    :ok
  end

  defp target!(root, target) do
    [change, task] = String.split(target, "/", parts: 2)
    path = Path.join([root, "openspec/changes", change, "tasks.md"])
    if !File.regular?(path), do: usage!("no tasks.md at #{path}")
    {path, task}
  end

  defp say(what, :ok), do: info("#{what}: written")
  defp say(what, {:error, reason}), do: Mix.shell().error("#{what}: #{reason}")

  defp info(text), do: Mix.shell().info(text)
end
