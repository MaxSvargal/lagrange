defmodule Lagrange.Loop.DepsRefresh do
  @moduledoc """
  Starts a served repository's dependency refresh on an audit finding of
  its base (`coding-loop/FR-577`). Each watch tick reads the checkout's
  `deps_base_finding` events and the `deps.audit` findings of the base
  tree's red verdicts, and starts the refresh once per package and
  advisory, recorded as a `deps_refresh` event.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Store.Event

  @finding ~r/^\s*(\S+): (\S+) \S+: (\S+)/m

  @type finding :: %{package: String.t(), advisory: String.t(), lock: String.t()}
  @type result :: :none | {:started, [finding()]} | {:waiting, String.t()}

  @doc """
  Starts the refresh for each finding at `root`'s base `commit` not yet
  refreshed. Options: `:refresh` (`fn root, finding -> any end`, the
  refresh to start; with none, the findings wait unstarted).
  """
  @spec tick(Path.t(), String.t(), keyword()) :: result()
  def tick(root, commit, opts \\ []) do
    case Enum.reject(findings(root, commit), &refreshed?(root, &1)) do
      [] ->
        :none

      new ->
        case opts[:refresh] do
          nil ->
            {:waiting,
             "no dependency refresh is set for #{Enum.map_join(new, ", ", & &1.package)}"}

          refresh ->
            Enum.each(new, &start(root, refresh, &1))
            {:started, new}
        end
    end
  end

  defp findings(root, commit) do
    events =
      for %{"data" => %{"package" => package, "advisory" => advisory} = data} <-
            Gatehouse.Events.read(root, kind: "deps_base_finding"),
          do: %{package: package, advisory: advisory, lock: data["lock"] || "mix.lock"}

    Enum.uniq_by(events ++ base_reds(root, commit), &{&1.package, &1.advisory})
  end

  defp base_reds(root, commit) do
    tree = Git.run!(root, ["rev-parse", commit <> "^{tree}"])

    for %{"tree" => ^tree, "failed" => failed} <- Gatehouse.Verdicts.all(root),
        %{"step" => "deps.audit", "finding" => text} <- failed || [],
        [_, lock, package, advisory] <- Regex.scan(@finding, text),
        do: %{package: package, advisory: advisory, lock: lock}
  end

  defp refreshed?(root, %{package: package, advisory: advisory}) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      kind == "deps_refresh" and data[:package] == ^package and data[:advisory] == ^advisory
    )
    |> Ash.exists?()
  end

  defp start(root, refresh, finding) do
    Ash.create!(
      Event,
      %{
        repo_root: root,
        kind: "deps_refresh",
        data: %{package: finding.package, advisory: finding.advisory, lock: finding.lock}
      },
      action: :record
    )

    refresh.(root, finding)
  end
end
