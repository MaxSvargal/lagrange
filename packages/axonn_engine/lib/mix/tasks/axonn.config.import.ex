defmodule Mix.Tasks.Axonn.Config.Import do
  use Boundary, classify_to: Axonn.Engine
  @shortdoc "Publishes the agent configuration files that differ"

  @moduledoc """
  Publishes, as the operator registered as EMAIL, each profile layer under
  `DIR/profiles/` whose settings differ from its current version, and
  nothing else:

      mix axonn.config.import DIR --as owner@example.com --note "why"

  The operator needs the agent-configuration permission. Each publish goes
  through the admin's action, so the same validation and audit apply, and
  one refusal publishes nothing.
  """
  use Mix.Task

  @requirements ["axonn.headless", "app.start"]

  @impl Mix.Task
  def run(args) do
    case OptionParser.parse(args, strict: [as: :string, note: :string]) do
      {opts, [dir], []} when is_list(opts) and length(opts) == 2 ->
        dir |> Axonn.Engine.Profiles.Files.import(opts[:as], opts[:note]) |> print()

      _usage ->
        Mix.shell().error(~s(usage: mix axonn.config.import DIR --as EMAIL --note "why"))
        exit({:shutdown, 1})
    end
  end

  defp print({:ok, lines}), do: Enum.each(lines, fn line -> Mix.shell().info(line) end)

  defp print({:error, line}) do
    Mix.shell().error(line)
    exit({:shutdown, 1})
  end
end
