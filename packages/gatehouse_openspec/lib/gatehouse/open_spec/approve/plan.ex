defmodule Gatehouse.OpenSpec.Approve.Plan do
  @moduledoc """
  What approving one change moves, decided before anything is written: the
  proposed contract becomes `contract.yaml` and the files under
  `proposed_contract_dir:` move to the same path less the proposed
  contract's directory (`verification/FR-1211`); a file under the proposed
  contract's directory that no setting moves refuses the change with
  `approve.proposed_unmoved` (`verification/FR-1210`), and a first approval
  whose test directory's target exists with `approve.contract_dir_exists`.
  `apply!/2` makes the moves.
  """
  @moduledoc tier: :internal

  @type t :: %{moves: [{Path.t(), Path.t()}]}

  @doc "The plan of `change`, or the refusal `{key, why}`."
  @spec decide(Path.t(), keyword(), map()) :: {:plan, t()} | {String.t(), String.t()}
  def decide(root, settings, change) do
    abs = Path.join(root, change.dir)
    yaml = settings[:proposed_contract]
    dir = tests_dir(yaml, settings[:proposed_contract_dir])
    tests = tests_moves(abs, yaml, dir)

    with nil <- unmoved(abs, yaml, Enum.map(tests, &elem(&1, 0))),
         nil <- target_exists(abs, yaml, dir, tests) do
      {:plan, %{moves: rooted(change.dir, yaml_move(abs, yaml) ++ tests)}}
    end
  end

  @doc "Makes the moves of `plan` under `root`; returns the paths it touched."
  @spec apply!(Path.t(), t()) :: [Path.t()]
  def apply!(root, plan) do
    for {from, to} <- plan.moves do
      File.mkdir_p!(Path.dirname(Path.join(root, to)))
      File.rename!(Path.join(root, from), Path.join(root, to))
    end

    for {from, _to} <- plan.moves, do: prune(root, Path.dirname(from))
    Enum.flat_map(plan.moves, fn {from, to} -> [from, to] end)
  end

  defp unmoved(abs, nil, _moved) do
    case files(abs, "proposed") do
      [] -> nil
      [first | _] -> refuse(first, "proposed_contract:")
    end
  end

  defp unmoved(abs, yaml, moved) do
    case Path.dirname(yaml) do
      "." ->
        nil

      dir ->
        case files(abs, dir) -- [yaml | moved] do
          [] -> nil
          [first | _] -> refuse(first, "proposed_contract_dir:")
        end
    end
  end

  defp refuse(file, setting),
    do:
      {"approve.proposed_unmoved",
       "#{file} would stay where it is: no `openspec: [#{setting}]` setting moves it, " <>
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

  defp files(abs, rel) do
    Path.join([abs, rel, "**", "*"])
    |> Path.wildcard(match_dot: true)
    |> Enum.filter(&File.regular?/1)
    |> Enum.map(&Path.relative_to(&1, abs))
    |> Enum.sort()
  end

  # Removes `dir` and each emptied parent up to the change folder.
  defp prune(root, dir) do
    if Path.basename(Path.dirname(dir)) != "changes" and File.rmdir(Path.join(root, dir)) == :ok,
      do: prune(root, Path.dirname(dir))
  end
end
