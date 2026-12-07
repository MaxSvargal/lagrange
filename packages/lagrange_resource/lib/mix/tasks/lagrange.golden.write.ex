defmodule Mix.Tasks.Lagrange.Golden.Write do
  use Boundary, classify_to: Lagrange.Resource

  @shortdoc "Re-records the golden files of the printed forms the diff touches"
  @moduledoc """
  Runs the golden law of the project's kits with writing on
  (`verification/FR-1245`): a form whose module or resource the diff touches
  is re-recorded under `test/golden/`, a form with no file is recorded, and
  any other difference still fails. `mix fix` runs it through the package's
  `:gatehouse_fixes`; a project with no golden file runs nothing.

      MIX_ENV=test mix lagrange.golden.write
      MIX_ENV=test mix lagrange.golden.write --first   # records the first files
  """
  @moduledoc tier: :public

  use Mix.Task

  @impl true
  def run(args) do
    {opts, rest} = OptionParser.parse_head!(args, strict: [first: :boolean])

    if opts[:first] || Path.wildcard("test/golden/*.form") != [] do
      if Mix.env() != :test,
        do: Mix.raise("run it as MIX_ENV=test mix lagrange.golden.write: it runs the suites")

      System.put_env("LAGRANGE_GOLDEN_WRITE", "1")
      Mix.Task.run("test", ["--only", "requirement:verification/FR-1245" | rest])
    else
      Mix.shell().info("golden: no test/golden/*.form file")
    end
  end
end
