defmodule Gatehouse.OpenSpec.ProposedContract do
  @moduledoc """
  A draft's proposed contract, at the `openspec: [proposed_contract:]`
  path under each open change, checked against its change
  (`verification/FR-1033`): it reads with `Gatehouse.OpenSpec.Contract`,
  every scenario id it lists is a scenario of the change's own spec
  deltas, and every full scenario id (`capability/FR-N/Sn`) the change's
  `tasks.md` names from those deltas is listed. Each finding names the
  change, the file and the id or entry. Without the setting nothing is
  read, and a change with no file there passes. `step/1` is the
  diff-scoped `precommit` step.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Contract, Tree}

  @anchor ~r/\{#([^}\s]+)\}/
  @scenario_heading ~r/^#+\s*Scenario:/
  @full_id ~r{(?<![\w/-])(?:[a-z0-9][a-z0-9-]*/)+FR-\d+[a-z]?/S\d+(?![\w/-])}

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)

    if settings[:proposed_contract] do
      tree = Tree.load(root, settings)
      Enum.flat_map(tree.changes, &change_findings(root, settings, &1))
    else
      []
    end
  end

  @doc """
  The ids of the open changes whose proposed contract, `specs/` or
  `tasks.md` `touched` changes, and the findings of those changes alone
  (`verification/FR-1046`); `:all` reads every open change.
  """
  @spec diff(Path.t(), Gatehouse.Touched.t()) :: {[String.t()], [Finding.t()]}
  def diff(root, touched) do
    settings = Gatehouse.OpenSpec.settings(root)

    case settings[:proposed_contract] do
      nil ->
        {[], []}

      path ->
        changes = Enum.filter(Tree.load(root, settings).changes, &touched?(&1, path, touched))
        {Enum.map(changes, & &1.id), Enum.flat_map(changes, &change_findings(root, settings, &1))}
    end
  end

  @doc """
  The `proposed_contract` step of `precommit` (`verification/FR-1046`):
  `diff/2` over the paths the work changed since it left the base,
  failing on any finding and naming how many changes it read.
  """
  @spec step(keyword()) :: Gatehouse.Step.t()
  def step(settings) do
    %Gatehouse.Step{
      name: "proposed_contract",
      checks:
        "the proposed contract of each open change whose contract, specs or tasks the diff changes (`verification/FR-1046`)",
      paths: [Path.join(Tree.changes_dir(settings[:root]), "**")],
      load: :steady,
      fix:
        {:edit,
         "each proposed contract entry printed above: list only the change's delta scenarios, every one its tasks verify, a project app or one a task names, and a test/…_test.exs path"},
      run: fn _argv -> run(Gatehouse.Config.root(), touched()) end
    }
  end

  @doc false
  @spec run(Path.t(), Gatehouse.Touched.t()) :: :ok | {:error, String.t()}
  def run(root, touched) do
    {read, findings} = diff(root, touched)
    Mix.shell().info("proposed_contract: #{length(read)} #{noun(read)} read")

    case findings do
      [] -> :ok
      _ -> {:error, Enum.map_join(findings, "\n", &("  " <> Finding.describe(&1)))}
    end
  end

  defp noun([_]), do: "change"
  defp noun(_), do: "changes"

  defp touched do
    case Gatehouse.Gates.changed() do
      nil -> :all
      paths -> MapSet.new(paths)
    end
  end

  defp touched?(_change, _path, :all), do: true

  defp touched?(change, path, touched) do
    exact = [Path.join(change.dir, path), change.tasks_path]
    specs = Path.join(change.dir, "specs") <> "/"
    Enum.any?(touched, &(&1 in exact or String.starts_with?(&1, specs)))
  end

  # The findings of one change's proposed contract; none without the
  # setting or the file. `Gatehouse.OpenSpec.Approve` refuses on them.
  @doc false
  @spec change_findings(Path.t(), keyword(), Tree.change()) :: [Finding.t()]
  def change_findings(root, settings, change) do
    with path when is_binary(path) <- settings[:proposed_contract],
         file = Path.join(change.dir, path),
         {:ok, text} <- File.read(Path.join(root, file)) do
      check(change, file, Contract.parse(text))
    else
      _ -> []
    end
  end

  defp check(change, file, {:error, problems}),
    do: for(problem <- problems, do: finding(change, file, problem))

  defp check(change, file, {:ok, contract}) do
    held = scenarios(change.deltas)
    listed = MapSet.new(contract.scenarios, & &1.id)

    unknown =
      for id <- Enum.uniq(Enum.map(contract.scenarios, & &1.id)),
          not MapSet.member?(held, id),
          do: finding(change, file, "lists #{id}, which no spec delta of the change holds")

    missing =
      for id <- Enum.uniq(Regex.scan(@full_id, change.tasks || "") |> List.flatten()),
          MapSet.member?(held, id),
          not MapSet.member?(listed, id),
          do: finding(change, file, "does not list #{id}, which tasks.md verifies")

    unknown ++ missing
  end

  defp scenarios(deltas) do
    for {_capability, _path, body} <- deltas,
        line <- String.split(body, "\n"),
        Regex.match?(@scenario_heading, line),
        [_, id] <- [Regex.run(@anchor, line)],
        into: MapSet.new(),
        do: id
  end

  defp finding(change, file, message),
    do: %Finding{
      rule: "proposed contract",
      file: file,
      message: "#{change.id}: #{file} #{message}"
    }
end
