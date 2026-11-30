defmodule Gatehouse.OpenSpec.Approve.Amendment do
  @moduledoc """
  What an approval moves out of a change's proposed directory, and whether
  an amended contract only widens the approved one: `verification/FR-1210`
  to `verification/FR-1213`. `refusal/4` decides before anything moves;
  `move/4` writes.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Contract, ContractComparator, Scr}

  @doc "The `{refusal key, reason}` for `change`, or `nil`."
  @spec refusal(Path.t(), keyword(), map(), boolean()) :: {String.t(), String.t()} | nil
  def refusal(root, settings, change, narrow?) do
    plan = plan(root, settings, change)
    unmoved(plan, change) || target_exists(plan) || narrows(root, settings, change, plan, narrow?)
  end

  @doc "Moves the proposed contract and its test directory; the paths it wrote or removed."
  @spec move(Path.t(), keyword(), map(), boolean()) :: [Path.t()]
  def move(root, settings, change, narrow?) do
    plan = plan(root, settings, change)
    removed = if narrow?, do: lacking(plan), else: []

    for rel <- removed, do: File.rm!(Path.join([root, plan.target, rel]))

    moves =
      for {from, to} <- plan.moves do
        File.mkdir_p!(Path.join(root, Path.dirname(to)))
        File.rename!(Path.join(root, from), Path.join(root, to))
        [from, to]
      end

    if plan.moves != [] and plan.dir != change.dir, do: rm_empty(root, plan)
    Enum.map(removed, &Path.join(plan.target, &1)) ++ List.flatten(moves)
  end

  # The proposed directory, every file under it, the moves the settings
  # plan and the test directory's target, all relative to `root`.
  defp plan(root, settings, change) do
    proposed = settings[:proposed_contract]
    tests = settings[:proposed_contract_dir]
    base = if proposed, do: Path.dirname(proposed), else: "proposed"
    dir = if base == ".", do: change.dir, else: Path.join(change.dir, base)
    yaml = proposed && Path.join(change.dir, proposed)
    tests_dir = tests && Path.join(change.dir, tests)
    target = tests && Path.join(change.dir, Path.relative_to(tests, base))

    files =
      if dir == change.dir,
        do: [],
        else: root |> files(dir) |> Enum.map(&Path.join(dir, &1))

    test_files =
      if tests_dir,
        do: for(f <- files, under?(f, tests_dir), do: Path.relative_to(f, tests_dir)),
        else: []

    moves =
      if(yaml && Path.join(root, yaml) |> File.regular?(),
        do: [{yaml, Path.join(change.dir, "contract.yaml")}],
        else: []
      ) ++ for(rel <- test_files, do: {Path.join(tests_dir, rel), Path.join(target, rel)})

    %{
      dir: dir,
      files: files,
      yaml: yaml,
      tests: tests_dir,
      test_files: test_files,
      target: target,
      moves: moves,
      approved: Path.join(change.dir, "contract.yaml"),
      root: root
    }
  end

  defp unmoved(plan, change) do
    stray =
      Enum.find(
        plan.files,
        &(&1 != plan.yaml and not (plan.tests != nil and under?(&1, plan.tests)))
      )

    cond do
      stray == nil ->
        nil

      plan.yaml == nil ->
        {"approve.proposed_unmoved",
         "#{change.id}: #{stray} would stay unmoved; set `openspec: [proposed_contract:]` to move it"}

      true ->
        {"approve.proposed_unmoved",
         "#{change.id}: #{stray} would stay unmoved; set `openspec: [proposed_contract_dir:]` to move it"}
    end
  end

  defp target_exists(%{test_files: []}), do: nil

  defp target_exists(plan) do
    if not File.regular?(Path.join(plan.root, plan.approved)) and
         File.dir?(Path.join(plan.root, plan.target)),
       do:
         {"approve.contract_dir_exists",
          "#{plan.target}/ exists and the change holds no contract.yaml; a first approval writes it"}
  end

  defp narrows(root, settings, change, plan, narrow?) do
    approved_path = Path.join(root, plan.approved)

    if plan.yaml && File.regular?(approved_path) && File.regular?(Path.join(root, plan.yaml)) do
      comparator = settings[:contract_comparator] || ContractComparator.Lines

      narrowed =
        sections(File.read!(approved_path), File.read!(Path.join(root, plan.yaml)), comparator) ++
          test_files(plan, comparator) ++
          if(narrow?, do: Enum.map(lacking(plan), &{anchor(plan, &1), "is removed"}), else: [])

      judge(root, change, narrowed, narrow?)
    end
  end

  defp judge(_root, _change, [], _narrow?), do: nil

  defp judge(_root, _change, narrowed, false) do
    {"approve.narrows",
     "narrows its approved contract: " <>
       Enum.map_join(narrowed, "; ", fn {anchor, why} -> "#{anchor} #{why}" end)}
  end

  defp judge(root, change, narrowed, true) do
    covered = covered(root, change)

    case Enum.reject(narrowed, fn {anchor, _} -> anchor in covered end) do
      [] ->
        nil

      uncovered ->
        {"approve.narrow_scr",
         "no accepted SCR in #{change.dir}/scr covers: " <>
           Enum.map_join(uncovered, ", ", &elem(&1, 0))}
    end
  end

  defp covered(root, change) do
    for file <- Path.wildcard(Path.join([root, change.dir, "scr", "*.md"])),
        text = File.read!(file),
        Scr.accepted?(text),
        anchor <- Scr.covers(text),
        into: MapSet.new(),
        do: anchor
  end

  defp sections(approved, proposed, comparator) do
    {:ok, approved} = map(approved)
    {:ok, proposed} = map(proposed)
    ours = scenarios(proposed)

    lost =
      for {id, entry} <- scenarios(approved),
          why = scenario(id, entry, ours[id]),
          do: {"contract.yaml##{id}", why}

    keys =
      for {key, value} <- Enum.sort(approved),
          key != "scenarios",
          why = section(comparator, key, value, proposed),
          do: {"contract.yaml##{key}", why}

    lost ++ keys
  end

  defp map(text) do
    case Contract.yaml(text) do
      {:ok, map} when is_map(map) -> {:ok, map}
      _ -> {:ok, %{}}
    end
  end

  defp scenarios(contract) do
    for entry <- List.wrap(contract["scenarios"]),
        is_map(entry),
        into: %{},
        do: {entry["id"], entry}
  end

  defp scenario(id, _entry, nil), do: "drops #{id}"

  defp scenario(id, entry, ours) do
    changed =
      for key <- ~w(id test app),
          entry[key] != ours[key],
          do: "#{key} #{entry[key]} to #{ours[key]}"

    if changed != [], do: "changes #{id}: " <> Enum.join(changed, ", ")
  end

  defp section(_comparator, key, _value, proposed) when not is_map_key(proposed, key),
    do: "drops #{key}"

  defp section(comparator, key, value, proposed) do
    case comparator.section(key, value, proposed[key]) do
      :additive -> nil
      {:narrower, reason} -> reason
    end
  end

  defp test_files(%{target: nil}, _comparator), do: []

  defp test_files(plan, comparator) do
    for rel <- plan.test_files,
        approved = Path.join([plan.root, plan.target, rel]),
        File.regular?(approved),
        verdict =
          comparator.test_file(
            Path.join(plan.target, rel),
            File.read!(approved),
            File.read!(Path.join([plan.root, plan.tests, rel]))
          ),
        verdict != :additive,
        do: {anchor(plan, rel), elem(verdict, 1)}
  end

  # The approved test files the proposed directory lacks.
  defp lacking(%{target: nil}), do: []

  defp lacking(plan) do
    if File.regular?(Path.join(plan.root, plan.approved)),
      do: plan.root |> files(plan.target) |> Enum.reject(&(&1 in plan.test_files)),
      else: []
  end

  defp anchor(plan, rel), do: Path.join(Path.basename(plan.target), rel)

  # The files under `dir`, relative to it, as the run's listing holds them
  # (`verification/FR-903`).
  defp files(root, dir) do
    for file <- Gatehouse.SourceRules.listed(root, dir <> "/**"),
        do: Path.relative_to(file, dir)
  end

  defp under?(path, dir), do: String.starts_with?(path, dir <> "/")

  # The proposed directory and each directory a moved file left, deepest first.
  defp rm_empty(root, plan) do
    dirs =
      for {from, _to} <- plan.moves,
          dir <- ancestors(Path.dirname(from), plan.dir),
          uniq: true,
          do: dir

    for dir <- Enum.sort_by(dirs, &(-String.length(&1))), do: File.rmdir(Path.join(root, dir))
  end

  defp ancestors(dir, top) when dir == top, do: [top]
  defp ancestors(dir, _top) when dir in [".", "/"], do: []
  defp ancestors(dir, top), do: [dir | ancestors(Path.dirname(dir), top)]
end
