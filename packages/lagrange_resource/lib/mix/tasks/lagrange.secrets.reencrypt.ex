defmodule Mix.Tasks.Lagrange.Secrets.Reencrypt do
  use Boundary, classify_to: Lagrange.Resource
  @shortdoc "Rewrites every declared secret from the previous platform key to the current one"

  @moduledoc """
  Runs `Lagrange.Resource.Secrets.Reencrypt` over every resource of the
  product (`platform/FR-282`) and prints one line per resource. Exits 1 when
  a value opened under neither key; that value is left as it was.

      LAGRANGE_SECRET_KEY=<new> LAGRANGE_SECRET_PREVIOUS_KEY=<old> mix lagrange.secrets.reencrypt

  Running it again changes nothing.
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    Mix.Task.run("app.start")

    case Lagrange.Resource.Secrets.Reencrypt.report() do
      {:ok, text} ->
        Mix.shell().info(text)

      {:error, text} ->
        Mix.shell().error(text)
        exit({:shutdown, 1})
    end
  end
end
