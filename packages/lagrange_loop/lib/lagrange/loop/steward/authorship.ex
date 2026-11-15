defmodule Lagrange.Loop.Steward.Authorship do
  @moduledoc """
  The steward's author check (`coding-loop/FR-366`): it never lands,
  approves or deploys work it wrote. Work it wrote is any commit whose
  message carries `Acted-By: steward`, on any commit of the lane and not
  only its last, and any branch a session the steward started made (the
  state's `started` list, filled from what each action reports).

  A land or a deploy reads the commits the row's `branches` bring over the
  base (the row's `base`, else `origin/main`, else `main`); a deploy of a
  row without branches reads its commit's own message; an approval reads
  every commit that touched the change's directory.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Steward.Audit

  @doc """
  Why the steward may not take `action` on `trigger` in `root` because it
  wrote the work, or nil; `started` is the branches its sessions made.
  """
  @spec own_work(atom(), map(), Path.t(), [String.t()]) :: String.t() | nil
  def own_work(action, trigger, root, started) when action in [:land, :deploy] do
    branches = branches(trigger)

    case Enum.filter(branches, &(&1 in started)) do
      [branch | _] ->
        "#{branch} was made by a session the steward started"

      [] ->
        base = base(trigger, root)

        Enum.find_value(branches, &marked(root, ["#{base}..#{&1}"], &1)) ||
          deploy_commit(action, branches, trigger, root)
    end
  end

  def own_work(:approve, %{"change" => change}, root, _started) when is_binary(change),
    do: marked(root, ["HEAD", "--", Path.join("openspec/changes", change)], change)

  def own_work(_action, _trigger, _root, _started), do: nil

  defp deploy_commit(:deploy, [], %{"commit" => commit}, root) when is_binary(commit),
    do: marked(root, ["-1", commit], commit)

  defp deploy_commit(_action, _branches, _trigger, _root), do: nil

  # The first commit of `range` whose message carries the mark, named.
  defp marked(root, range, what) do
    case System.cmd("git", ["log", "--no-merges", "--format=%H%x00%B%x01"] ++ range,
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        out
        |> String.split("\x01")
        |> Enum.map(&String.trim_leading/1)
        |> Enum.reject(&(&1 == ""))
        |> Enum.find_value(fn commit ->
          [sha, body] = String.split(commit, "\x00", parts: 2)

          if marked?(body),
            do: "#{what} has commit #{String.slice(sha, 0, 12)}, which carries #{Audit.mark()}"
        end)

      {out, _} ->
        "the steward cannot read the commits of #{what}: #{String.trim(out)}"
    end
  end

  defp marked?(body),
    do: body |> String.split("\n") |> Enum.any?(&(String.trim(&1) == Audit.mark()))

  @doc "The base a row's branches are read over: its `base`, else `origin/main`, else `main`."
  @spec base(map(), Path.t()) :: String.t()
  def base(%{"base" => base}, _root) when is_binary(base), do: base

  def base(_trigger, root) do
    Enum.find(["origin/main", "main"], "main", fn ref ->
      match?({_, 0}, System.cmd("git", ["rev-parse", "--verify", "--quiet", ref], cd: root))
    end)
  end

  @doc "The branches a row names, from a comma list or a list."
  @spec branches(map()) :: [String.t()]
  def branches(row) do
    case row["branches"] do
      list when is_list(list) -> list
      text when is_binary(text) -> String.split(text, ",", trim: true)
      _ -> []
    end
  end
end
