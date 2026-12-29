defmodule Gatehouse.OpenSpec.Escalation do
  @moduledoc """
  What an orchestrator's approval leaves to the person, as far as the
  change's files show it (`verification/FR-1008`): a change that edits the
  principles or the OpenSpec settings, a `critical` change, one whose
  `autonomy:` is `human-authored` or `human` (`verification/FR-1115`), and a
  proposed contract naming a resource or a scenario app its proposal does not.

  A change edits the principles when a patch at its folder's top, under
  `patches/` or under `person/` targets a `principles.md` or a line of its
  `tasks.md` names one. It edits the settings when a patch targets
  `.gatehouse.exs` or `openspec/config.yaml`, or a task line names
  `openspec/config.yaml` or an `openspec:` key. A proposal names a resource
  by its module, or by the module's last segment in backticks, and an app
  by its name as a word.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Contract, Metadata, Tree}

  @settings_files ~w(.gatehouse.exs openspec/config.yaml)

  @doc """
  Why `change` is the person's to decide, each reason a clause that
  follows "it" (`verification/FR-1049`); `[]` when the orchestrator may
  approve it.
  """
  @spec reasons(Path.t(), keyword(), Tree.change()) :: [String.t()]
  def reasons(root, settings, change) do
    dir = Path.join(root, change.dir)
    targets = patch_targets(dir)
    tasks = String.split(change.tasks || "", "\n")

    principles(targets, tasks) ++
      openspec_settings(targets, tasks) ++
      critical(change) ++ autonomy(change) ++ widened(dir, settings[:proposed_contract])
  end

  defp principles(targets, tasks) do
    in_tasks = for line <- tasks, [path] <- Regex.scan(~r{[\w./-]*principles\.md}, line), do: path
    named = Enum.filter(targets, &(Path.basename(&1) == "principles.md")) ++ in_tasks

    case Enum.uniq(named) do
      [] -> []
      paths -> ["edits the principles (#{Enum.join(paths, ", ")})"]
    end
  end

  defp openspec_settings(targets, tasks) do
    if Enum.any?(targets, &(&1 in @settings_files)) or
         Enum.any?(tasks, &(&1 =~ "openspec/config.yaml" or &1 =~ "`openspec: ")),
       do: ["edits the OpenSpec settings"],
       else: []
  end

  defp critical(change) do
    if Metadata.text(change.metadata, "blast_radius") == "critical",
      do: ["is `blast_radius: critical`"],
      else: []
  end

  defp autonomy(change) do
    value = Metadata.text(change.metadata, "autonomy")
    if value in ["human-authored", "human"], do: ["is `autonomy: #{value}`"], else: []
  end

  defp widened(_dir, nil), do: []

  defp widened(dir, proposed) do
    with {:ok, text} <- Gatehouse.SourceCache.read(Path.join(dir, proposed)),
         {:ok, contract} <- Contract.parse(text) do
      proposal =
        case Gatehouse.SourceCache.read(Path.join(dir, "proposal.md")) do
          {:ok, proposal} -> proposal
          {:error, _} -> ""
        end

      resources =
        for %{"module" => module} <- List.wrap(contract.keys["resources"]),
            module = to_string(module),
            not names_module?(proposal, module),
            do:
              "names in its proposed contract the resource #{module}, which its proposal does not"

      apps =
        for app <- Enum.uniq(for(%{app: app} <- contract.scenarios, app, do: app)),
            not (proposal =~ ~r/(?<![\w])#{Regex.escape(app)}(?![\w])/),
            do: "names in its proposed contract the app #{app}, which its proposal does not"

      resources ++ apps
    else
      _ -> []
    end
  end

  defp names_module?(proposal, module) do
    last = module |> String.split(".") |> List.last()
    String.contains?(proposal, module) or String.contains?(proposal, "`#{last}`")
  end

  defp patch_targets(dir) do
    for glob <- ["*.{patch,diff}", "patches/*.{patch,diff}", "person/*.{patch,diff}"],
        file <- Path.wildcard(Path.join(dir, glob)),
        line <- file |> File.read!() |> String.split("\n"),
        [_, path] <- [Regex.run(~r/^\+\+\+ b\/(\S+)/, line)],
        uniq: true,
        do: path
  end
end
