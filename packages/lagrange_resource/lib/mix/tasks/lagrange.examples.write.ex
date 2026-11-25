defmodule Mix.Tasks.Lagrange.Examples.Write do
  use Boundary, classify_to: Lagrange.Resource

  @shortdoc "Writes the access matrix and the derived-key lock from a run of the suites"
  @moduledoc """
  Runs `mix test` with the derived suites writing what they decide
  (`verification/FR-1234`, `verification/FR-1236`): each
  `Lagrange.Examples.Matrix` suite its rows of the access matrix file, and
  each `Lagrange.Examples.Domain` suite its new keys into the derived-key
  lock. Arguments pass to `mix test`.

      MIX_ENV=test mix lagrange.examples.write test/my_app/access_test.exs
      MIX_ENV=test mix lagrange.examples.write --change loosen-notes test/my_app/access_test.exs

  A matrix row that turns from `refuse` to `allow`, and a lock row whose key
  the run no longer derives, are written only with `--change <id>`, which
  ends the row in `# change: <id>`; without it the run fails naming the row.
  """
  @moduledoc tier: :public

  use Mix.Task

  @impl true
  def run(args) do
    if Mix.env() != :test,
      do: Mix.raise("run it as MIX_ENV=test mix lagrange.examples.write: it runs the test suites")

    {opts, rest} = OptionParser.parse_head!(args, strict: [change: :string])
    System.put_env("LAGRANGE_EXAMPLES_WRITE", "1")
    if change = opts[:change], do: System.put_env("LAGRANGE_EXAMPLES_CHANGE", change)
    Mix.Task.run("test", rest)
  end
end
