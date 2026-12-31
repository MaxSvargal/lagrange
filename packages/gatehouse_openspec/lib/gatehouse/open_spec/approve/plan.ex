defmodule Gatehouse.OpenSpec.Approve.Plan do
  @moduledoc """
  What approving one change moves, decided before anything is written: the
  proposed contract becomes `contract.yaml` and the files under
  `proposed_contract_dir:` move to the same path less the proposed
  contract's directory (`verification/FR-1211`); a file under the proposed
  contract's directory that no setting moves refuses the change with
  `approve.proposed_unmoved` (`verification/FR-1210`), and a first approval
  whose test directory's target exists with `approve.contract_dir_exists`.
  A `proposed_contract_dir:` that is a file or holds none refuses it too
  (`verification/FR-12279`).
  When the change already holds a `contract.yaml`, the proposed one only
  widens it (`verification/FR-1212`): each approved scenario keeps every
  key it has (`verification/FR-12278`), and each other approved key and each replaced
  `contract/` file is judged additive by the comparator
  `openspec: [contract_comparator:]` names; else `approve.narrows`.
  With `narrow?` (`verification/FR-1213`) a narrowed element, and each
  approved `contract/` file the proposed test directory lacks, is allowed
  when an accepted SCR in the change's `scr/` names it on a `Covers:`
  line (`contract.yaml#<scenario id>`, `contract.yaml#<key>` or
  `contract/<path>`); else `approve.narrow_scr`; the plan then holds each
  narrowed element's reason and the covering SCRs. `apply!/2` makes the
  moves and removes the covered files the proposed directory lacks.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Contract, ContractComparator, Scr}

  @type t :: %{
          moves: [{Path.t(), Path.t()}],
          removes: [Path.t()],
          kind: :first | :amendment | :narrowing,
          narrowed: [String.t()],
          scrs: [{Path.t(), String.t()}]
        }

  @doc "The plan of `change`, or the refusal `{key, why}`."
  @spec decide(Path.t(), keyword(), map(), boolean()) ::
          {:plan, t()} | {String.t(), String.t()}
  def decide(root, settings, change, narrow? \\ false) do
    abs = Path.join(root, change.dir)
    yaml = settings[:proposed_contract]
    dir = tests_dir(yaml, settings[:proposed_contract_dir])
    tests = tests_moves(abs, yaml, dir)

    with nil <- no_tests(abs, dir, tests),
         nil <- unmoved(abs, change.dir, yaml, Enum.map(tests, &elem(&1, 0))),
         nil <- target_exists(abs, yaml, dir, tests) do
      moves = yaml_move(abs, yaml) ++ tests
      amended? = moves != [] and File.regular?(Path.join(abs, "contract.yaml"))
      narrowed = if(amended?, do: narrowed(abs, comparator(settings), moves), else: [])
      lacking = if(amended? and narrow?, do: lacking(abs, yaml, dir, tests), else: [])

      cond do
        narrowed == [] and lacking == [] ->
          {:plan,
           %{
             moves: rooted(change.dir, moves),
             removes: [],
             kind: if(amended?, do: :amendment, else: :first),
             narrowed: [],
             scrs: []
           }}

        not narrow? ->
          {"approve.narrows",
           "narrows its approved contract: " <> Enum.map_join(narrowed, "; ", &elem(&1, 1))}

        true ->
          covered(abs, change.dir, moves, narrowed, lacking)
      end
    end
  end

  @doc """
  Why the proposed tests of an already approved `change` may not move, or nil
  (`verification/FR-1117`): one whose target exists, unless a proposed contract
  waits, whose approval judges it (`verification/FR-1212`), or one that neither
  contract names.
  """
  @spec late(Path.t(), keyword(), map()) :: {String.t(), String.t()} | nil
  def late(root, settings, change) do
    abs = Path.join(root, change.dir)
    yaml = settings[:proposed_contract]
    amends? = yaml_move(abs, yaml) != []

    named =
      for path <- ["contract.yaml" | List.wrap(yaml)],
          {:ok, text} <- [File.read(Path.join(abs, path))],
          {:ok, contract} <- [Contract.parse(text)],
          %{test: test} <- contract.scenarios,
          do: test

    Enum.find_value(tests_moves(abs, yaml, tests_dir(yaml, settings[:proposed_contract_dir])), fn
      {from, to} ->
        cond do
          File.exists?(Path.join(abs, to)) ->
            unless amends?,
              do: {"approve.late_test", "#{from} would overwrite the approved #{to}"}

          to not in named ->
            {"approve.late_test", "#{from} is a test the change's contract does not name"}

          true ->
            nil
        end
    end)
  end

  @doc "Whether the proposed folder of `change` holds anything to approve."
  @spec waiting?(Path.t(), keyword(), map()) :: boolean()
  def waiting?(root, settings, change) do
    abs = Path.join(root, change.dir)
    yaml = settings[:proposed_contract] || "proposed/contract.yaml"

    case Path.dirname(yaml) do
      "." -> File.regular?(Path.join(abs, yaml))
      dir -> files(abs, dir) != []
    end
  end

  @doc "Makes the moves and removals of `plan` under `root`; returns the paths it touched."
  @spec apply!(Path.t(), t()) :: [Path.t()]
  def apply!(root, plan) do
    for {from, to} <- plan.moves do
      File.mkdir_p!(Path.dirname(Path.join(root, to)))
      File.rename!(Path.join(root, from), Path.join(root, to))
    end

    for path <- plan.removes, do: File.rm!(Path.join(root, path))
    for {from, _to} <- plan.moves, do: prune(root, Path.dirname(from))
    for path <- plan.removes, do: prune(root, Path.dirname(path))
    Enum.flat_map(plan.moves, fn {from, to} -> [from, to] end) ++ plan.removes
  end

  # Each approved `contract/` file the proposed test directory does not replace.
  defp lacking(_abs, _yaml, nil, _tests), do: []

  defp lacking(abs, yaml, dir, tests) do
    replaced = Enum.map(tests, &elem(&1, 1))

    for file <- files(abs, Path.relative_to(dir, Path.dirname(yaml))),
        file not in replaced,
        do: {file, "drops #{file}"}
  end

  defp covered(abs, dir, moves, narrowed, lacking) do
    scrs =
      for path <- Path.wildcard(Path.join([abs, "scr", "*.md"])),
          text = File.read!(path),
          Scr.accepted?(text),
          do: {Path.relative_to(path, abs), text}

    elements = narrowed ++ lacking
    anchors = Enum.map(elements, &elem(&1, 0))
    covers = for {_path, text} <- scrs, anchor <- Scr.covers(text), do: anchor

    case Enum.reject(elements, fn {anchor, _why} -> anchor in covers end) do
      [] ->
        {:plan,
         %{
           moves: rooted(dir, moves),
           removes: for({file, _why} <- lacking, do: Path.join(dir, file)),
           kind: :narrowing,
           narrowed: Enum.map(elements, &elem(&1, 1)),
           scrs:
             Enum.filter(scrs, fn {_, text} -> Enum.any?(Scr.covers(text), &(&1 in anchors)) end)
         }}

      uncovered ->
        {"approve.narrow_scr",
         "no accepted SCR in scr/ covers " <>
           Enum.map_join(uncovered, "; ", fn {anchor, why} -> "#{anchor} (#{why})" end)}
    end
  end

  # verification/FR-12279: a tests directory that is there holds a test.
  defp no_tests(abs, dir, []) when is_binary(dir) do
    path = Path.join(abs, dir)

    cond do
      File.dir?(path) -> {"approve.proposed_contract", "has an empty tests folder #{dir}/"}
      File.exists?(path) -> {"approve.proposed_contract", "#{dir} is a file, not a tests folder"}
      true -> nil
    end
  end

  defp no_tests(_abs, _dir, _tests), do: nil

  defp unmoved(abs, rel, nil, _moved) do
    case files(abs, "proposed") do
      [] -> nil
      [first | _] -> refuse(rel, first, "proposed_contract:")
    end
  end

  defp unmoved(abs, rel, yaml, moved) do
    case Path.dirname(yaml) do
      "." ->
        nil

      dir ->
        case files(abs, dir) -- [yaml | moved] do
          [] -> nil
          [first | _] -> refuse(rel, first, "proposed_contract_dir:")
        end
    end
  end

  defp refuse(rel, file, setting),
    do:
      {"approve.proposed_unmoved",
       "#{file} would stay where it is (#{Path.join(rel, file)}): no `openspec: [#{setting}]` setting moves it, " <>
         "so the change would read approved without it"}

  # The test directory, when it sits under the proposed contract's directory.
  defp tests_dir(nil, _dir), do: nil
  defp tests_dir(_yaml, nil), do: nil

  defp tests_dir(yaml, dir) do
    base = Path.dirname(yaml)
    if base != "." and String.starts_with?(dir, base <> "/"), do: dir
  end

  defp tests_moves(_abs, _yaml, nil), do: []

  defp tests_moves(abs, yaml, dir),
    do: for(file <- files(abs, dir), do: {file, Path.relative_to(file, Path.dirname(yaml))})

  defp target_exists(_abs, _yaml, _dir, []), do: nil

  defp target_exists(abs, yaml, dir, _tests) do
    target = Path.relative_to(dir, Path.dirname(yaml))

    if File.dir?(Path.join(abs, target)) and not File.regular?(Path.join(abs, "contract.yaml")),
      do:
        {"approve.contract_dir_exists",
         "#{target}/ already exists and the change holds no contract.yaml, so moving #{dir}/ " <>
           "there would mix a first approval with files nobody approved"}
  end

  defp yaml_move(_abs, nil), do: []

  defp yaml_move(abs, yaml),
    do: if(File.regular?(Path.join(abs, yaml)), do: [{yaml, "contract.yaml"}], else: [])

  defp rooted(dir, moves),
    do: for({from, to} <- moves, do: {Path.join(dir, from), Path.join(dir, to)})

  defp comparator(settings),
    do: settings[:contract_comparator] || ContractComparator.Lines

  # Each approved element the moves would narrow, as `{anchor, reason}`; an
  # anchor is `contract.yaml#<scenario id or key>` or the `contract/` path.
  defp narrowed(abs, comparator, moves) do
    for {from, to} <- moves,
        File.regular?(Path.join(abs, to)),
        narrowed <- compare(comparator, to, read(abs, to), read(abs, from)),
        do: narrowed
  end

  defp compare(comparator, "contract.yaml", approved, proposed) do
    case {Contract.parse(approved), Contract.parse(proposed)} do
      {{:ok, approved}, {:ok, proposed}} ->
        scenarios(approved, proposed) ++
          keys(comparator, approved.keys, proposed.keys)

      {{:error, problems}, _} ->
        [{"contract.yaml", "the approved contract.yaml " <> Enum.join(problems, "; ")}]

      {_, {:error, problems}} ->
        [{"contract.yaml", "the proposed contract " <> Enum.join(problems, "; ")}]
    end
  end

  defp compare(comparator, path, approved, proposed) do
    case comparator.test_file(path, approved, proposed) do
      :additive -> []
      {:narrower, why} -> [{path, "#{path}: #{why}"}]
    end
  end

  defp scenarios(approved, proposed) do
    for was <- approved.keys["scenarios"] || [],
        now = Enum.find(proposed.keys["scenarios"] || [], &(&1["id"] == was["id"])),
        why <- scenario_changes(was, now),
        do: {"contract.yaml#" <> was["id"], why}
  end

  defp scenario_changes(%{"id" => id}, nil), do: ["drops the scenario #{id}"]

  defp scenario_changes(%{"id" => id} = was, now) do
    for key <- Enum.uniq(["test", "app" | Enum.sort(Map.keys(was))]), was[key] != now[key] do
      case key do
        "test" -> "moves the test of #{id} from #{was[key]} to #{now[key]}"
        "app" -> "moves #{id} from the app #{was[key]} to #{now[key]}"
        _ -> "changes `#{key}:` of the scenario #{id}"
      end
    end
  end

  defp keys(comparator, approved, proposed) do
    for {key, was} <- Enum.sort(approved),
        key != "scenarios",
        why <- [key_change(comparator, key, was, Map.fetch(proposed, key))],
        why != nil,
        do: {"contract.yaml#" <> to_string(key), why}
  end

  defp key_change(_comparator, key, _was, :error), do: "drops #{key}"

  defp key_change(comparator, key, was, {:ok, now}) do
    case comparator.section(to_string(key), was, now) do
      :additive -> nil
      {:narrower, why} -> "#{key}: #{why}"
    end
  end

  defp read(abs, rel), do: File.read!(Path.join(abs, rel))

  defp files(abs, rel) do
    for file <- Gatehouse.SourceRules.listed(Path.join(abs, rel), "**", excluded: true),
        path = Path.join(rel, file),
        File.regular?(Path.join(abs, path)),
        do: path
  end

  # Removes `dir` and each emptied parent up to the change folder.
  defp prune(root, dir) do
    if Path.basename(Path.dirname(dir)) != "changes" and File.rmdir(Path.join(root, dir)) == :ok,
      do: prune(root, Path.dirname(dir))
  end
end
