defmodule Mix.Tasks.Gatehouse.Openspec.Check do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Runs every OpenSpec process check"
  @moduledoc """
  Runs each check of `Gatehouse.OpenSpec.checks/0` over the `openspec:` tree
  `.gatehouse.exs` configures, prints every finding and raises when one
  blocks (`verification/FR-9200`).

      mix gatehouse.openspec.check [--base REF]
      mix gatehouse.openspec.check --all
      mix gatehouse.openspec.check --baseline

  By default only findings in what the diff against the base touches block
  (`Gatehouse.OpenSpec.Scope`). `--all` sweeps the whole tree and blocks on a
  count over `openspec/check.baseline`, rewriting the file when a count fell;
  `--baseline` writes the file from the sweep.
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Scope

  @impl Mix.Task
  def run(args) do
    {opts, _rest} =
      OptionParser.parse!(args, strict: [base: :string, all: :boolean, baseline: :boolean])

    root = Gatehouse.Config.root()
    Mix.Task.run("gatehouse.openspec.schemas")

    cond do
      opts[:baseline] ->
        Scope.write(root, Scope.counts(Scope.live(root, [])))
        Mix.shell().info("openspec: wrote #{Scope.path(root)}")

      opts[:all] ->
        live = Scope.live(root, [])
        report(Scope.ratchet(root, live), fn -> fell(root, Scope.counts(live)) end)

      true ->
        ref = opts[:base] || Gatehouse.Base.ref(root)
        report(Scope.judge(root, {:diff, ref}), fn -> :ok end)
    end
  end

  defp report(judged, on_clean) do
    failed =
      for {check, findings} <- judged, findings != [], reduce: [] do
        acc ->
          name = inspect(check)
          text = Enum.map_join(findings, "\n", &("  " <> Gatehouse.Finding.describe(&1)))
          Mix.shell().info("#{name}:\n#{text}")
          if Enum.any?(findings, & &1.blocking), do: [name | acc], else: acc
      end

    case failed do
      [] ->
        on_clean.()
        Mix.shell().info("openspec: clean")

      names ->
        Mix.raise("openspec: #{names |> Enum.reverse() |> Enum.join(", ")} failed")
    end
  end

  defp fell(root, counts) do
    if Scope.read(root) not in [nil, counts] do
      Scope.write(root, counts)
      Mix.shell().info("openspec: a count fell; rewrote #{Scope.path(root)}")
    end
  end
end
