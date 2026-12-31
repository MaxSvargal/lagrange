defmodule Mix.Tasks.Gatehouse.Openspec.AshVerify do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Grades an implementation against a change's contract.yaml"
  @moduledoc """
  Grades a change's `contract.yaml` against the Ash DSL and the scenario
  tests in the change, as `Gatehouse.OpenSpec.AshVerify` does
  (`verification/FR-1077`). Exits 0 satisfied, 1 remaining work, 2 scope
  creep, 3 cannot grade. With `--base REF`, a change the diff from REF does
  not touch and only a missing capability keeps from grading prints one
  warning line and exits 0 (`verification/FR-1309`). The paths of a
  contract's `non_goals` are matched against the diff from REF, by default
  the project's base ref (`verification/FR-1220`).

      mix gatehouse.openspec.ash_verify <change>
      mix gatehouse.openspec.ash_verify <change> --base main
      mix gatehouse.openspec.ash_verify <change> --snapshot
      mix gatehouse.openspec.ash_verify <change> --format json --strict
      mix gatehouse.openspec.ash_verify <change> --isolate regressions --isolate-limit 5
      mix gatehouse.openspec.ash_verify <change> --order-dependent-is-work --emit-tasks
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.AshVerify
  alias Gatehouse.OpenSpec.AshVerify.Output

  @requirements ["app.config"]

  @switches [
    format: :string,
    base: :string,
    snapshot: :boolean,
    strict: :boolean,
    emit_tasks: :boolean,
    isolate: :string,
    isolate_limit: :integer,
    order_dependent_is_work: :boolean
  ]

  @impl Mix.Task
  def run(argv) do
    {opts, args} = OptionParser.parse!(argv, strict: @switches)

    if Keyword.get(opts, :isolate, "all") not in ~w(all regressions none),
      do: Mix.raise("--isolate takes all, regressions or none")

    change =
      case args do
        [change | _] -> change
        [] -> Mix.raise("usage: mix gatehouse.openspec.ash_verify <change> [--format json]")
      end

    settings = AshVerify.settings()

    if opts[:snapshot], do: snapshot(change, settings), else: grade(change, settings, opts)
  end

  defp snapshot(change, settings) do
    path = AshVerify.snapshot(change, settings, AshVerify.state(settings))
    Mix.shell().info("snapshot written: #{path} (change #{change})")
  end

  defp grade(change, settings, opts) do
    {result, code} = AshVerify.grade(change, settings, opts)

    cond do
      opts[:format] == "json" ->
        IO.puts(Output.json(result, code))

      warning = result["untouched_warning"] ->
        Mix.shell().info(warning)

      true ->
        for {level, line} <- Output.lines(result, code, opts),
            do: apply(Mix.shell(), level, [line])
    end

    if code != 0, do: System.at_exit(fn _ -> exit({:shutdown, code}) end)
  end
end
