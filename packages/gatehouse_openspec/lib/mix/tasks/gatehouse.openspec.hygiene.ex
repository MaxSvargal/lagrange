defmodule Mix.Tasks.Gatehouse.Openspec.Hygiene do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Gives each living requirement an id and each scenario an anchor"
  @moduledoc """
  Rewrites each living spec as `Gatehouse.OpenSpec.Hygiene` says
  (`verification/FR-1072`) and lists the requirements over five normative
  sentences without failing. `--check` writes nothing and fails naming each
  heading it would change.

      mix gatehouse.openspec.hygiene [--check]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Hygiene

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [check: :boolean])
    root = Gatehouse.Config.root()
    check? = Keyword.get(opts, :check, false)

    if !check?, do: Enum.each(Hygiene.write(root), &Mix.shell().info("rewrote #{&1}"))

    case Gatehouse.Gates.run_check(Hygiene, root) do
      {:ok, ""} -> :ok
      {:ok, text} -> Mix.shell().info("openspec hygiene: reported\n" <> text)
      {:failed, text} -> Mix.raise("openspec hygiene:\n" <> text)
    end
  end
end
