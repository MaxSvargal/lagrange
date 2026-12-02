defmodule Gatehouse.OpenSpec.Approve.Plan do
  @moduledoc """
  What approving one change moves, decided before anything is written
  (`verification/FR-1210`): the proposed contract becomes `contract.yaml`,
  and a file under the proposed contract's directory that no setting moves
  refuses the change with `approve.proposed_unmoved`. `apply!/2` makes the
  moves.
  """
  @moduledoc tier: :internal

  @type t :: %{moves: [{Path.t(), Path.t()}]}

  @doc "The plan of `change`, or the refusal `{key, why}`."
  @spec decide(Path.t(), keyword(), map()) :: {:plan, t()} | {String.t(), String.t()}
  def decide(root, settings, change) do
    abs = Path.join(root, change.dir)
    yaml = settings[:proposed_contract]

    case unmoved(abs, yaml) do
      nil -> {:plan, %{moves: rooted(change.dir, yaml_move(abs, yaml))}}
      refusal -> refusal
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

  defp unmoved(abs, nil) do
    case files(abs, "proposed") do
      [] -> nil
      [first | _] -> refuse(first, "proposed_contract:")
    end
  end

  defp unmoved(abs, yaml) do
    case Path.dirname(yaml) do
      "." ->
        nil

      dir ->
        case files(abs, dir) -- [yaml] do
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
