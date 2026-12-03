defmodule LagrangeHost.Trunk do
  @moduledoc """
  The commit a host serves against the deploy remote's default branch: the merged check
  (`deployment/FR-312`), merging the serving commit into a deploy (`deployment/FR-1942`),
  publishing what went live at `refs/deployed/<host>` (`deployment/FR-1943`) and the live
  commits that branch lacks (`deployment/FR-1944`).
  """
  @moduledoc tier: :internal

  alias LagrangeHost.Report

  @doc "The ref on the deploy remote naming the commit `host` serves."
  @spec ref(String.t()) :: String.t()
  def ref(host), do: "refs/deployed/#{host}"

  @doc """
  What a deploy of HEAD does with the serving commit: `:none` when nothing is served,
  `:replaced` when `replaces` names it, `:contained` when HEAD holds it, else `{:merge, sha}`
  once the commit is in the checkout, fetched from `refs/deployed/<host>` when missing.
  Raises on a `replaces` naming another commit, and on a serving commit it cannot fetch.
  """
  @spec serving!(Path.t(), String.t(), String.t(), String.t() | nil, String.t() | nil) ::
          :none | :replaced | :contained | {:merge, String.t()}
  def serving!(_root, _remote, _host, nil, _replaces), do: :none

  def serving!(_root, _remote, _host, serving, replaces) when is_binary(replaces) do
    if byte_size(replaces) >= 7 and String.starts_with?(serving, replaces) do
      :replaced
    else
      Mix.raise(
        "host.deploy: --replaces #{replaces} is not the serving commit #{serving}; pass " <>
          "--replaces #{serving} to deploy HEAD without it, or drop the flag to merge it"
      )
    end
  end

  def serving!(root, remote, host, serving, nil) do
    known!(root, remote, host, serving)

    if ancestor?(root, serving, "HEAD"), do: :contained, else: {:merge, serving}
  end

  @doc """
  Merges `serving` into HEAD and returns the merged commits, `%h %s` each. A failed merge is
  aborted, leaving HEAD and the working tree as they were, and raises naming the files.
  """
  @spec merge!(Path.t(), String.t()) :: [String.t()]
  def merge!(root, serving) do
    commits = log(root, "HEAD..#{serving}")

    case git(root, identity(root) ++ ["merge", "--no-edit", serving]) do
      {_, 0} ->
        commits

      {output, _status} ->
        conflicts = lines(git(root, ["diff", "--name-only", "--diff-filter=U"]))
        git(root, ["merge", "--abort"])

        why =
          if conflicts == [],
            do: String.trim(output),
            else: "conflicts in " <> Enum.join(conflicts, ", ")

        Mix.raise(
          "host.deploy: merging the serving commit #{serving} into HEAD failed: #{why}; the " <>
            "merge is aborted. Merge it by hand and deploy, or pass --replaces #{serving} to " <>
            "deploy HEAD without it"
        )
    end
  end

  @doc """
  Raises unless the deploy remote's default branch, fetched first, holds every commit of
  `sha` that `serving` does not. A checkout without the remote is not checked.
  """
  @spec merged!(Path.t(), String.t(), String.t(), String.t() | nil) :: :ok
  def merged!(root, remote, sha, serving) do
    if remote?(root, remote) do
      branch =
        case default_branch(root, remote) do
          {:ok, branch} ->
            branch

          {:error, reason} ->
            Mix.raise(
              "host.deploy: #{remote}'s default branch is unknown: #{reason}; run " <>
                "`git remote set-head #{remote} --auto`, or pass --allow-unmerged"
            )
        end

      with {:error, reason} <- fetch(root, remote, branch),
           do: Mix.raise("host.deploy: fetching #{remote}/#{branch} failed: #{reason}")

      live = if serving && commit?(root, serving), do: [serving], else: []

      case git(root, ["rev-list", "--max-count=1", sha, "--not", "#{remote}/#{branch}" | live]) do
        {"", 0} ->
          :ok

        _not_merged ->
          Mix.raise(
            "host.deploy: HEAD #{String.slice(sha, 0, 12)} is not on #{remote}/#{branch}, so " <>
              "the host would serve a commit #{branch} lacks; merge it into #{branch}, push " <>
              "and deploy from there, or pass --allow-unmerged to deploy it anyway"
          )
      end
    end

    :ok
  end

  @doc """
  Pushes `sha` to `refs/deployed/<host>` on the deploy remote, replacing it, as a report
  item; nil for a checkout with no remote at all, and a failing item for one whose remotes
  lack the deploy remote.
  """
  @spec publish(Path.t(), String.t(), String.t(), String.t()) :: Report.item() | nil
  def publish(root, remote, host, sha) do
    refspec = "#{sha}:#{ref(host)}"

    case remote?(root, remote) && git(root, ["push", "--quiet", "--force", remote, refspec]) do
      {_, 0} ->
        Report.item("ok", "deployed", "#{ref(host)} on #{remote} names #{sha}")

      {output, _status} ->
        Report.item(
          "fail",
          "deployed",
          "pushing #{ref(host)} to #{remote} failed, so the next deploy cannot merge " <>
            "#{sha}: #{String.trim(output)}",
          "git push --force #{remote} #{refspec}"
        )

      false ->
        if lines(git(root, ["remote"])) != [], do: lacks_remote(remote, host, refspec, sha)
    end
  end

  defp lacks_remote(remote, host, refspec, sha) do
    Report.item(
      "fail",
      "deployed",
      "this checkout has no remote #{remote}, the deploy remote, so #{ref(host)} was " <>
        "not published and the next deploy cannot merge #{sha}",
      "git remote add #{remote} URL && git push --force #{remote} #{refspec}"
    )
  end

  @doc """
  The `warn` item `trunk` naming the commits of `serving` that the deploy remote's default
  branch lacks, fetched first; nil when it holds them all or the checkout has no such remote.
  """
  @spec lacking(Path.t(), String.t(), String.t(), String.t()) :: Report.item() | nil
  def lacking(root, remote, host, serving) do
    if remote?(root, remote) do
      with {:ok, branch} <- default_branch(root, remote),
           :ok <- fetch(root, remote, branch),
           :ok <- known(root, remote, host, serving) do
        case log(root, "#{remote}/#{branch}..#{serving}") do
          [] ->
            nil

          commits ->
            Report.item(
              "warn",
              "trunk",
              "#{remote}/#{branch} lacks #{length(commits)} live commit(s) of " <>
                "#{String.slice(serving, 0, 12)}: #{Enum.join(commits, "; ")}; merge them " <>
                "into #{branch}",
              "merge them into #{branch}"
            )
        end
      else
        {:error, reason} ->
          Report.item(
            "warn",
            "trunk",
            "comparing the serving #{String.slice(serving, 0, 12)} with #{remote}'s default " <>
              "branch failed: #{reason}"
          )
      end
    end
  end

  defp identity(root) do
    case git(root, ["config", "user.email"]) do
      {_, 0} -> []
      _unset -> ["-c", "user.name=host.deploy", "-c", "user.email=host.deploy@localhost"]
    end
  end

  defp known!(root, remote, host, serving) do
    with {:error, reason} <- known(root, remote, host, serving),
         do:
           Mix.raise(
             "host.deploy: the serving commit #{serving} is unknown: #{reason}; fetch it and " <>
               "merge it into HEAD, or pass --replaces #{serving} to deploy HEAD without it"
           )
  end

  defp known(root, remote, host, serving) do
    if commit?(root, serving) do
      :ok
    else
      fetched = git(root, ["fetch", "--quiet", "--no-tags", remote, ref(host)])

      cond do
        commit?(root, serving) ->
          :ok

        match?({_, 0}, fetched) ->
          {:error, "#{remote}'s #{ref(host)} does not hold it"}

        true ->
          {:error, "fetching #{remote} #{ref(host)} failed: #{String.trim(elem(fetched, 0))}"}
      end
    end
  end

  defp default_branch(root, remote) do
    with {_, status} when status != 0 <-
           git(root, ["symbolic-ref", "--short", "refs/remotes/#{remote}/HEAD"]),
         {output, 0} <- git(root, ["ls-remote", "--symref", remote, "HEAD"]),
         [_, branch] <- Regex.run(~r{^ref: refs/heads/(\S+)\s+HEAD$}m, output) do
      {:ok, branch}
    else
      {short, 0} -> {:ok, short |> String.trim() |> String.replace_prefix("#{remote}/", "")}
      {output, _status} -> {:error, String.trim(output)}
      nil -> {:error, "#{remote} names no HEAD branch"}
    end
  end

  defp fetch(root, remote, branch) do
    case git(root, ["fetch", "--quiet", remote, branch]) do
      {_, 0} -> :ok
      {output, _status} -> {:error, String.trim(output)}
    end
  end

  defp remote?(root, remote), do: match?({_, 0}, git(root, ["remote", "get-url", remote]))

  defp commit?(root, sha),
    do: match?({_, 0}, git(root, ["cat-file", "-e", "#{sha}^{commit}"]))

  defp ancestor?(root, sha, of),
    do: match?({_, 0}, git(root, ["merge-base", "--is-ancestor", sha, of]))

  defp log(root, range), do: lines(git(root, ["log", "--format=%h %s", range]))

  defp lines({output, 0}), do: String.split(output, "\n", trim: true)
  defp lines(_failed), do: []

  defp git(root, args),
    do:
      System.cmd("git", args,
        cd: root,
        stderr_to_stdout: true,
        env: [{"GIT_TERMINAL_PROMPT", "0"}]
      )
end
