defmodule Gatehouse.OpenSpec.ProposedContract do
  @moduledoc """
  A draft's proposed contract, at the `openspec: [proposed_contract:]`
  path under each open change, checked against its change
  (`verification/FR-1033`): it reads with `Gatehouse.OpenSpec.Contract`,
  every scenario id it lists is a scenario of the change's own spec
  deltas, and every full scenario id (`capability/FR-N/Sn`) the change's
  `tasks.md` names from those deltas is listed. Each entry's `app:` is an
  app of the project or named in backticks by a task line of the change,
  and its `test:` starts with `test/` (or `<tree>/<its app>/test/`, for a
  tree of `openspec: [trees:]`) and ends in `_test.exs`
  (`verification/FR-1046`); a row equal to the approved contract's is not
  judged so (`verification/FR-9171`). Each `test:` under `contract/` has its file
  in the proposed tests folder, `proposed_contract_dir:` or the one beside the
  proposed contract, and that folder is not empty (`verification/FR-1114`). Each finding names the
  change, the file and
  the id or entry. Without the setting nothing is read, and a change with
  no file there passes. `step/1` is the diff-scoped `precommit` step.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Contract, Tree}

  @anchor ~r/\{#([^}\s]+)\}/
  @scenario_heading ~r/^#+\s*Scenario:/
  @full_id ~r{(?<![\w/-])(?:[a-z0-9][a-z0-9-]*/)+FR-\d+[a-z]?/S\d+(?![\w/-])}
  @task_line ~r/^\s*-\s*\[[ xX]\]/
  @backticked ~r/`([^`]+)`/

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)

    if settings[:proposed_contract] do
      tree = Tree.load(root, settings)
      apps = apps(root, settings)
      Enum.flat_map(tree.changes, &change_findings(root, settings, &1, apps))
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
        apps = apps(root, settings)
        findings = Enum.flat_map(changes, &change_findings(root, settings, &1, apps))
        {Enum.map(changes, & &1.id), findings}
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
      paths:
        for(
          file <- [settings[:proposed_contract], "specs/**", "tasks.md"],
          do: Path.join([Tree.changes_dir(settings[:root]), "*", file])
        ),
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
  # setting or the file. With `apps`, the project's apps, also the entry
  # rules of `verification/FR-1046`. `Gatehouse.OpenSpec.Approve` refuses
  # on the findings without them.
  @doc false
  @spec change_findings(Path.t(), keyword(), Tree.change(), MapSet.t() | nil) :: [Finding.t()]
  def change_findings(root, settings, change, apps \\ nil) do
    with path when is_binary(path) <- settings[:proposed_contract],
         file = Path.join(change.dir, path),
         {:ok, text} <- File.read(Path.join(root, file)) do
      parsed = Contract.parse(text)

      check(change, file, parsed) ++
        tests(root, change, file, parsed, settings[:proposed_contract_dir] || Path.rootname(path)) ++
        entries(change, file, unapproved(parsed, root, change), apps, settings[:trees])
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

  defp tests(_root, _change, _file, {:error, _}, _dir), do: []

  defp tests(root, change, file, {:ok, contract}, dir) do
    at = Path.join(root, change.dir)
    folder = Path.join(at, dir)
    amended? = File.regular?(Path.join(at, "contract.yaml"))

    empty =
      if File.ls(folder) == {:ok, []},
        do: [finding(change, file, "has an empty tests folder #{dir}/")],
        else: []

    missing =
      for "contract/" <> rest = test <- Enum.uniq(Enum.map(contract.scenarios, & &1.test)),
          not File.regular?(Path.join(folder, rest)),
          not (amended? and File.regular?(Path.join(at, test))),
          do: finding(change, file, "names the test #{test}, and #{dir}/ does not hold it")

    empty ++ missing
  end

  # `parsed` without the rows the change's approved contract holds unchanged.
  defp unapproved({:ok, contract}, root, change) do
    with {:ok, text} <- File.read(Path.join([root, change.dir, "contract.yaml"])),
         {:ok, approved} <- Contract.parse(text) do
      {:ok, %{contract | scenarios: Enum.reject(contract.scenarios, &(&1 in approved.scenarios))}}
    else
      _ -> {:ok, contract}
    end
  end

  defp unapproved(error, _root, _change), do: error

  defp entries(_change, _file, _parsed, nil, _trees), do: []
  defp entries(_change, _file, {:error, _}, _apps, _trees), do: []

  defp entries(change, file, {:ok, contract}, apps, trees) do
    named = task_names(change.tasks)

    unknown_apps =
      for app <- Enum.uniq(for(%{app: app} <- contract.scenarios, app, do: app)),
          not MapSet.member?(apps, app),
          not Enum.any?(named, &names_app?(&1, app)),
          do:
            finding(
              change,
              file,
              "maps a scenario to app: #{app}, which is no app of the project " <>
                "and no task line of the change names"
            )

    bad_tests =
      for %{id: id, test: test, app: app} <- contract.scenarios,
          not test_path?(own_test(test, app, trees)),
          do:
            finding(
              change,
              file,
              "maps #{id} to test: #{test}, which does not start with test/ " <>
                "(or <tree>/<app>/test/ for its own app) and end in _test.exs"
            )

    unknown_apps ++ bad_tests
  end

  defp own_test(test, nil, _trees), do: test

  defp own_test(test, app, trees) do
    Enum.find_value(trees, test, fn tree ->
      prefix = Path.join(tree, app) <> "/"
      String.starts_with?(test, prefix) && String.replace_prefix(test, prefix, "")
    end)
  end

  defp test_path?(test),
    do: String.starts_with?(test, "test/") and String.ends_with?(test, "_test.exs")

  defp task_names(nil), do: []

  defp task_names(tasks) do
    for line <- String.split(tasks, "\n"),
        Regex.match?(@task_line, line),
        [_, name] <- Regex.scan(@backticked, line),
        do: name
  end

  defp names_app?(name, app), do: name =~ ~r/(?<![\w])#{Regex.escape(app)}(?![\w])/

  # The apps of the project: the `app:` of each `mix.exs` at a tree of
  # `openspec: [trees:]` or one level under it.
  defp apps(root, settings) do
    for tree <- settings[:trees],
        dir <- [Path.join(root, tree) | Path.wildcard(Path.join([root, tree, "*"]))],
        mix = Path.join(dir, "mix.exs"),
        File.regular?(mix),
        [_, app] <- [Regex.run(~r/\bapp:\s*:(\w+)/, File.read!(mix))],
        into: MapSet.new(),
        do: app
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
