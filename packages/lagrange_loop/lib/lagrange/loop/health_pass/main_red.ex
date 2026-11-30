defmodule Lagrange.Loop.HealthPass.MainRed do
  @moduledoc """
  The main record part of the health pass (`coding-loop/FR-1968`): a red
  record of the last full prove of `main` in the land queue of checkout
  `root` (`Gatehouse.OpenSpec.Land.Main`) is the finding `main-red:REPO`, so
  its alert item opens once, keeps while the record stays red and is
  resolved by the next green record (`coding-loop/FR-1617`). It is the one
  `main-red` signal of `make-the-land-queue-the-one-landing-path`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Land.{Main, Store}
  alias Lagrange.Loop.Steward.Repository

  @doc "The finding of the main record of checkout `root`, `nil` for no check."
  @spec findings(Path.t() | nil) :: [map()]
  def findings(nil), do: []

  def findings(root) do
    with true <- File.exists?(Path.join(root, ".git")),
         dir = Store.dir(root),
         %{"state" => "red"} = record <- Main.read(dir) do
      [finding(Repository.name(root), record, Main.path(dir))]
    else
      _ -> []
    end
  end

  defp finding(repo, record, path) do
    sha = String.slice(record["sha"] || "", 0, 12)
    steps = Enum.join(record["steps"] || [], ", ")
    tests = record["tests"] || []
    tested = if tests == [], do: "", else: "; #{length(tests)} failing tests"
    green = if g = record["green_sha"], do: "; last green #{String.slice(g, 0, 12)}", else: ""

    %{
      key: "main-red:" <> repo,
      cause: "main #{sha} red at #{steps}#{tested}#{green}",
      evidence: record["log"] || path,
      act: "fix forward on main; the next green prove of main resolves this"
    }
  end
end
