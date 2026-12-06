defmodule Gatehouse.Githooks.PostCommit do
  @moduledoc """
  The `post-commit` hook's logic (`coding-loop/FR-612`): starts the claim
  command of `.gatehouse.exs` `githooks: [claim: CMD]` as
  `CMD --branch NAME C`, detached, for each change C the new commit ticks a
  task of or names in a `Change:` trailer, and writes its start to
  `gatehouse/claim.log` under the common git directory.
  """

  @spec run(Path.t(), keyword()) :: :ok
  def run(root, opts \\ []) do
    env = Keyword.get_lazy(opts, :env, &System.get_env/0)
    host = Keyword.get_lazy(opts, :host, &host/0)

    with nil <- env["LAGRANGE_LOOP_RUN"],
         command when is_binary(command) <-
           Gatehouse.Config.get(:githooks, [], root) |> Keyword.get(:claim),
         {:ok, branch} <- branch(root),
         false <- landed?(root),
         [_ | _] = changes <- changes(root) do
      name = if branch == base(root), do: "main@" <> host, else: branch
      log = log_path(root)
      File.mkdir_p!(Path.dirname(log))
      Enum.each(changes, &start(root, command, name, &1, log, Keyword.get(opts, :detach, true)))
    end

    :ok
  end

  defp start(root, command, name, change, log, detach?) do
    line = "#{command} --branch #{name} #{change}"
    File.write!(log, line <> " started\n", [:append])

    System.cmd(
      "sh",
      ["-c", "(#{line} </dev/null >>#{quote_arg(log)} 2>&1#{if detach?, do: " &"})"],
      cd: root,
      stderr_to_stdout: true
    )
  end

  defp quote_arg(text), do: "'" <> String.replace(text, "'", "'\\''") <> "'"

  defp branch(root) do
    case git(root, ["symbolic-ref", "-q", "--short", "HEAD"]) do
      {name, 0} when name != "" -> {:ok, name}
      _detached -> :detached
    end
  end

  defp base(root), do: Gatehouse.Config.get(:base, "main", root)

  defp landed?(root) do
    {refs, 0} =
      git(root, ["for-each-ref", "--format=%(refname)", "refs/remotes/*/" <> base(root)])

    refs
    |> String.split("\n", trim: true)
    |> Enum.any?(&(elem(git(root, ["merge-base", "--is-ancestor", "HEAD", &1]), 1) == 0))
  end

  defp changes(root) do
    {files, _} = git(root, ["diff-tree", "--root", "--no-commit-id", "--name-only", "-r", "HEAD"])
    {trailers, _} = git(root, ["log", "-1", "--format=%(trailers:key=Change,valueonly)", "HEAD"])

    ticked =
      for "openspec/changes/" <> rest = path <- String.split(files, "\n", trim: true),
          [change, "tasks.md"] <- [String.split(rest, "/")],
          change != "archive",
          ticks?(root, path),
          do: change

    (ticked ++ String.split(trailers, "\n", trim: true))
    |> Enum.map(&String.trim/1)
    |> Enum.uniq()
  end

  defp ticks?(root, path) do
    {diff, _} =
      git(root, ["diff-tree", "-p", "--root", "--no-commit-id", "-r", "HEAD", "--", path])

    diff =~ ~r/^\+\s*- \[x\]/m
  end

  defp log_path(root) do
    {dir, 0} = git(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"])
    Path.join([dir, "gatehouse", "claim.log"])
  end

  defp host, do: :inet.gethostname() |> elem(1) |> List.to_string()

  defp git(root, args) do
    {out, status} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    {String.trim(out), status}
  end
end
