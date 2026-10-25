defmodule Mix.Tasks.Axonn.Config.Resolve do
  use Boundary, classify_to: Axonn.Engine
  @shortdoc "Prints what an agent subject resolves to, and why"

  @moduledoc """
  Prints the profile a launch of SUBJECT would resolve to, each value with
  the layer that set it or the cap that clamped it (`admin-console/FR-024`),
  through the resolver a launch calls:

      mix axonn.config.resolve coder --tenant ID
      mix axonn.config.resolve coder.execute --plan free --attempt 2

  With no `--plan` or `--tenant`, the global layers and the shipped defaults.
  """
  use Mix.Task

  @requirements ["axonn.headless", "app.start"]

  @impl Mix.Task
  def run(args) do
    case OptionParser.parse(args, strict: [plan: :string, tenant: :string, attempt: :integer]) do
      {opts, [subject], []} ->
        subject |> Axonn.Engine.Profiles.Files.resolve(opts) |> print()

      _usage ->
        Mix.shell().error(
          "usage: mix axonn.config.resolve SUBJECT [--plan P] [--tenant ID] [--attempt N]"
        )

        exit({:shutdown, 1})
    end
  end

  defp print({:ok, lines}), do: Enum.each(lines, fn line -> Mix.shell().info(line) end)

  defp print({:error, line}) do
    Mix.shell().error(line)
    exit({:shutdown, 1})
  end
end
