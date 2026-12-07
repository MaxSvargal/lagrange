defmodule Lagrange.Loop.HealthPass.LandedDraft do
  @moduledoc """
  The landed-draft part of the health pass (`coding-loop/FR-2044`): an open
  change with `status: draft` in checkout `root` whose scenario ids a tracked
  test of that checkout already cites with `@tag scenario:` is the finding
  `landed-draft:REPO:CHANGE`. Its work landed ahead of its approval, so the
  draft waits on a reconcile no other finding names: approve it, then tick
  the tasks whose cited tests are green, or drop it.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Steward.Repository

  @scenario ~r/\{#([a-z0-9-]+\/FR-\d+\/S\d+)\}/
  @cited ~S'scenario: "[a-z0-9-]+/FR-[0-9]+/S[0-9]+"'
  @status ~r/^status:\s*(\S+)\s*$/m

  @doc "The findings of checkout `root`, `nil` for no check."
  @spec findings(Path.t() | nil) :: [map()]
  def findings(nil), do: []

  def findings(root) do
    with true <- File.exists?(Path.join(root, ".git")),
         [_ | _] = drafts <- drafts(root) do
      cited = cited(root)
      repo = Repository.name(root)
      for {change, ids} <- drafts, finding = finding(repo, change, ids, cited), do: finding
    else
      _ -> []
    end
  end

  defp drafts(root) do
    for meta <-
          Path.wildcard(Path.join(root, "openspec/changes/*/.openspec.yaml"), match_dot: true),
        dir = Path.dirname(meta),
        draft?(File.read!(meta)),
        ids = scenarios(dir),
        ids != [],
        do: {Path.basename(dir), ids}
  end

  defp draft?(meta) do
    case Regex.run(@status, meta) do
      [_, status] -> status == "draft"
      nil -> true
    end
  end

  defp scenarios(dir) do
    Path.join(dir, "specs/**/*.md")
    |> Path.wildcard()
    |> Enum.flat_map(&Regex.scan(@scenario, File.read!(&1), capture: :all_but_first))
    |> List.flatten()
    |> Enum.uniq()
  end

  # Scenario id => the tracked test files citing it; an untracked file is
  # not on the base.
  defp cited(root) do
    case Git.run(root, ["grep", "-o", "-E", @cited, "--", "*.exs"]) do
      {:ok, out} ->
        for line <- String.split(out, "\n", trim: true),
            [file, tag] <- [String.split(line, ":", parts: 2)],
            [_, id] <- [Regex.run(~r/"(.+)"/, tag)],
            reduce: %{} do
          acc -> Map.update(acc, id, [file], &Enum.uniq([file | &1]))
        end

      {:error, _} ->
        %{}
    end
  end

  defp finding(repo, change, ids, cited) do
    hits = Enum.filter(ids, &Map.has_key?(cited, &1))

    if hits != [] do
      files = hits |> Enum.flat_map(&cited[&1]) |> Enum.uniq() |> Enum.sort()

      %{
        key: "landed-draft:#{repo}:#{change}",
        cause:
          "draft #{change} has #{length(hits)} of #{length(ids)} scenarios cited by tests " <>
            "on the base: #{Enum.join(files, ", ")}",
        evidence: "openspec/changes/#{change}",
        act: "approve, then tick the tasks whose cited tests are green; or drop the draft"
      }
    end
  end
end
