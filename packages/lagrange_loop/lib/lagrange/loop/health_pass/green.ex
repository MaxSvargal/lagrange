defmodule Lagrange.Loop.HealthPass.Green do
  @moduledoc """
  The green checks of the health pass (`coding-loop/FR-1648`): a mirror whose
  `main` is ahead of a `green` committed over `green_age_hours` ago is one
  `green:behind:REPO` finding; a repository whose newest `green_reds`
  `green-full` verdict rows of the host stream are all red is one
  `green:proofs:REPO` finding. A stream that cannot be read is
  `health:unread:verdicts`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Verdicts}

  @doc "The `green:behind:` findings of the bare `mirrors` at `now`."
  @spec behind([Path.t()], DateTime.t(), keyword()) :: [map()]
  def behind(mirrors, now, limits) do
    bound = limits[:green_age_hours]

    for mirror <- mirrors,
        {:ok, green} <- [bare(mirror, ["rev-parse", "--verify", "-q", "refs/heads/green"])],
        {:ok, count} <- [
          bare(mirror, ["rev-list", "--count", "refs/heads/green..refs/heads/main"])
        ],
        {ahead, ""} <- [Integer.parse(count)],
        ahead > 0,
        {:ok, seconds} <- [bare(mirror, ["log", "-1", "--format=%ct", green])],
        {epoch, ""} <- [Integer.parse(seconds)],
        age = DateTime.diff(now, DateTime.from_unix!(epoch)),
        age > bound * 3600 do
      repo = mirror |> Path.basename() |> Path.rootname(".git")

      %{
        key: "green:behind:" <> repo,
        cause:
          "green of #{repo} is #{String.slice(green, 0, 9)}, committed #{age(age)} ago, and main is " <>
            "#{ahead} commits ahead of it; no nightly proof moved it in #{bound} h",
        evidence: "git --git-dir=#{mirror} rev-list --count green..main",
        act:
          "read the newest green-full rows of #{repo} in the verdict stream and " <>
            "#{mirror}/lagrange-green-failed, fix what failed on main and start " <>
            "lagrange-green-full.service again"
      }
    end
  end

  @doc "The `green:proofs:` findings of the verdict stream at `path` (`nil`: none)."
  @spec proofs(Path.t() | nil, keyword()) :: [map()]
  def proofs(nil, _limits), do: []

  def proofs(path, limits) do
    case File.read(path) do
      {:ok, text} -> text |> Verdicts.parse() |> streaks(path, limits[:green_reds])
      {:error, :enoent} -> []
      {:error, reason} -> [unread(path, reason)]
    end
  end

  defp streaks(rows, path, n) do
    rows
    |> Enum.filter(&(&1["row"] == "verdict" and &1["gate"] == "green-full"))
    |> Enum.filter(&(is_binary(&1["repo"]) and &1["repo"] != ""))
    |> Enum.group_by(& &1["repo"])
    |> Enum.sort()
    |> Enum.flat_map(fn {repo, rows} ->
      newest = Enum.take(rows, -n)

      if length(newest) == n and Enum.all?(newest, &(&1["status"] == "red")),
        do: [streak(repo, newest, path)],
        else: []
    end)
  end

  defp streak(repo, rows, path) do
    named =
      Enum.map_join(rows, "; ", fn r ->
        "#{String.slice(r["commit"] || "", 0, 9)} (exit #{r["exit"]}, #{r["ended_at"]}) failed " <>
          "#{Enum.join(List.wrap(r["failed"]), ", ")}, log #{r["log"]}"
      end)

    %{
      key: "green:proofs:" <> repo,
      cause: "the last #{length(rows)} nightly proofs of #{repo} were red: #{named}",
      evidence: "#{path}, green-full verdict rows of #{repo}",
      act:
        "read the logs, fix the failing steps on main (a load or timeout red too), and start " <>
          "lagrange-green-full.service again"
    }
  end

  defp unread(path, reason) do
    %{
      key: "health:unread:verdicts",
      cause: "the verdict stream cannot be read: #{:file.format_error(reason)}",
      evidence: path,
      act: "give the health pass's account read access to the verdict stream"
    }
  end

  defp bare(mirror, args), do: Git.run(mirror, ["--git-dir=." | args])

  defp age(seconds) when seconds >= 2 * 86_400, do: "#{div(seconds, 86_400)} days"
  defp age(seconds), do: "#{div(seconds, 3600)} h"
end
