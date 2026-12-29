defmodule Lagrange.Loop.Unpushed do
  @moduledoc """
  The landings of a repository its mirror does not hold: whether the local
  base is ahead of the mirror by them alone (`coding-loop/FR-1546`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Store.Event

  @kinds ~w(landed task_landed plan_landed)

  @doc """
  The environment of a landing's gate in `root`: a base ahead of the mirror
  is accepted when each commit it gained is a merge the loop recorded as
  landed and unpushed; any other commit ahead leaves the refusal standing.
  """
  @spec env(Path.t(), String.t()) :: [{String.t(), String.t()}]
  def env(root, base) do
    ahead = "refs/remotes/origin/#{base}..refs/heads/#{base}"

    with {:ok, out} <- Git.run(root, ["rev-list", "--first-parent", ahead]),
         [_ | _] = commits <- String.split(out),
         [] <- commits -- recorded(root, commits) do
      [{"GATEHOUSE_MIRROR_AHEAD_OK", "1"}]
    else
      _ -> []
    end
  end

  defp recorded(root, commits) do
    root
    |> landings("false")
    |> Ash.Query.filter(fragment("(?->>'merge') = ANY(?)", data, ^commits))
    |> Ash.Query.select([:data])
    |> Ash.read!()
    |> Enum.map(& &1.data["merge"])
  end

  defp landings(root, pushed) do
    Ash.Query.filter(
      Event,
      repo_root == ^root and kind in ^@kinds and fragment("(?->>'pushed') = ?", data, ^pushed)
    )
  end
end
