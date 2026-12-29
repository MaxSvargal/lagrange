defmodule Lagrange.Loop.PushedClaims do
  @moduledoc """
  `coding-loop/FR-613`: the changes an unmerged branch pushed to the
  mirror holds, `%{change => "branch, pushed"}`. A reading writes no claim
  ref; a branch is diffed once per tip commit, and a branch whose commits
  `main` holds already (`Gatehouse.OpenSpec.Carried.landed?/4`) holds nothing.
  """

  alias Gatehouse.OpenSpec.{Carried, IdClaims}
  alias Lagrange.Loop.Git

  @ns "refs/lagrange/pushed/"
  @ask_ms 40_000
  @no_prompt [{"GIT_TERMINAL_PROMPT", "0"}]
  @tasks ~r{^openspec/changes/(?!archive/)([^/]+)/tasks\.md$}

  @doc """
  Reads the mirror of `root`: branches other than `main`, the `:base` and
  the loop's own run branches, unmerged and with a tip younger than
  `:lapse_hours`. A fetch that fails or outlasts its time leaves the branches
  fetched before. `ask: false` asks git nothing about what `main` holds: a
  branch with no known answer holds its changes, and so does one not asked
  about in the pass's 40 seconds. `fetch: false` reads the
  branches fetched last. `:diff` replaces `changes/3` for a test.
  """
  @spec read(Path.t(), keyword()) :: %{String.t() => String.t()}
  def read(root, opts \\ []) do
    with remote when is_binary(remote) <- IdClaims.remote(root),
         _ <- opts[:fetch] == false or fetch(root, remote),
         {:ok, out} <- Git.run(root, listing(opts)) do
      diff = opts[:diff] || (&changes/3)
      limit = (opts[:lapse_hours] || 6) * 3600
      now = System.os_time(:second)
      main = Git.commit(root, @ns <> "main")
      until = System.monotonic_time(:millisecond) + @ask_ms

      out
      |> String.split("\n", trim: true)
      |> Enum.map(&String.split/1)
      |> Enum.filter(fn [ref, _sha, time] ->
        own?(ref, opts) and now - String.to_integer(time) <= limit
      end)
      |> Enum.flat_map(fn [ref, sha, _time] ->
        branch = String.replace_prefix(ref, @ns, "")
        changes = cached(root, sha, fn -> diff.(root, sha, ref) end)
        landed? = changes != [] and landed?(root, main, sha, changes, ask?(opts, until))
        for change <- changes, not landed?, do: {change, branch}
      end)
      |> Enum.sort()
      |> Map.new(fn {change, branch} -> {change, "#{branch}, pushed"} end)
    else
      _ -> %{}
    end
  end

  # The branch's own commits, not a diff from the merge base: after cross
  # merges git has several bases, and a diff from one lists what `main` landed.
  @doc false
  @spec changes(Path.t(), String.t(), String.t()) :: [String.t()]
  def changes(root, tip, _ref) do
    args = ["log", "--no-merges", "--format=", "--name-only", @ns <> "main.." <> tip]

    case Git.run(root, args ++ ["--", "openspec/changes"]) do
      {:ok, out} ->
        for line <- out |> String.split("\n", trim: true) |> Enum.uniq(),
            [_, change] <- [Regex.run(@tasks, line)],
            do: change

      _ ->
        []
    end
  end

  defp fetch(root, remote),
    do:
      Git.run(
        root,
        ["fetch", "-q", "--no-tags", "--prune", remote, "+refs/heads/*:" <> @ns <> "*"],
        env: @no_prompt,
        timeout: 30
      )

  defp listing(_opts) do
    [
      "for-each-ref",
      "--no-merged=" <> @ns <> "main",
      "--format=%(refname) %(objectname) %(committerdate:unix)",
      @ns
    ]
  end

  defp own?(ref, opts) do
    branch = String.replace_prefix(ref, @ns, "")

    branch not in ["main", opts[:base]] and not String.starts_with?(branch, ["loop/", "plan/"])
  end

  defp ask?(opts, until),
    do: opts[:ask] != false and System.monotonic_time(:millisecond) < until

  # `coding-loop/FR-613/S4`: a branch whose commits `main` holds already,
  # by patch or by a `Progress:` line, holds nothing; `Carried` keeps the answer.
  defp landed?(_root, nil, _sha, _changes, _ask), do: false

  defp landed?(root, main, sha, changes, false),
    do: Carried.known_landed?(root, main, sha, changes)

  defp landed?(root, main, sha, changes, true), do: Carried.landed?(root, main, sha, changes)

  defp cached(root, sha, fun) do
    key = {__MODULE__, Path.expand(root), sha}

    case :persistent_term.get(key, nil) do
      nil ->
        value = fun.()
        :persistent_term.put(key, value)
        value

      value ->
        value
    end
  end
end
