defmodule Mix.Tasks.Gatehouse.DepsDrift do
  use Boundary, classify_to: Gatehouse

  @shortdoc "Names the dependency bumps the locks need: advisories, retirements, breaking releases"
  @moduledoc """
  Prints one candidate per unaccepted advisory or retired package and per
  direct dependency whose latest release lies outside its requirement
  (`testing/FR-1385`, `Gatehouse.DepsDrift`). It is a report, not a gate: it
  exits 0 whatever it finds, and non-zero only when an audit or
  `mix hex.outdated` cannot run, naming which.

      mix gatehouse.deps_drift          # one line per candidate
      mix gatehouse.deps_drift --json   # the candidates as a JSON list
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: command(argv, [])

  @doc false
  # `argv` as `run/1` takes it; `opts` are `Gatehouse.DepsDrift.candidates/2`'s
  # plus `:root`.
  @spec command([String.t()], keyword()) :: :ok
  def command(argv, opts) do
    {parsed, _rest, _invalid} = OptionParser.parse(argv, strict: [json: :boolean])
    root = Keyword.get_lazy(opts, :root, &Gatehouse.Config.root/0)

    case Gatehouse.DepsDrift.candidates(root, Keyword.delete(opts, :root)) do
      {:ok, candidates} ->
        if parsed[:json] do
          IO.puts(JSON.encode!(candidates))
        else
          Enum.each(candidates, &IO.puts(Gatehouse.DepsDrift.describe(&1)))
          IO.puts("deps.drift: #{length(candidates)} candidate(s)")
        end

      {:error, errors} ->
        Mix.raise(
          "deps.drift: an audit could not run:\n" <> Enum.map_join(errors, "\n", &("  " <> &1))
        )
    end
  end
end
