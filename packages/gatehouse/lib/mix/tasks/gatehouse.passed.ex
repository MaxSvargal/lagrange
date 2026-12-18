defmodule Mix.Tasks.Gatehouse.Passed do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Exits 0 when a gate's full clean pass is recorded for a commit"
  @moduledoc """
  Reads `_build/<gate>.passed` and exits 0 when it records a full pass of
  `gate` on a clean tree at `commit`, else exits 1 naming `mix <gate>`
  (`testing/FR-940`). When the loaded project defines `gate` as an alias that
  records no pass, the message names the missing step (`testing/FR-1286`);
  otherwise, when the project's `mix.exs` holds such an alias, the message
  names its line and the step to append (`testing/FR-1226`). A row in another
  worktree of the same repository counts when its tree is `commit`'s tree here and
  this checkout is clean, and the answer names that worktree (`testing/FR-1411`).
  It runs no step but the one below, so the pre-push hook calls it.

  `precommit`, the gate the trunk pre-push reads (`testing/FR-1190`), also
  passes on a green `precommit` verdict of the commit's tree
  (`testing/FR-1113`) and on a recorded `prepush` pass of the commit
  (`testing/FR-9158`). Short of those it never runs the whole gate
  (`testing/FR-9182`): the pass of the newest passed ancestor stands when only
  `openspec/`, `docs/` or `*.md` paths changed since it (`priv/gettext/` is
  code), else the checkout clean at `commit` runs
  `mix gatehouse.run precommit --since ANCESTOR`.

  With `openspec.check` it takes the commits a push sends and exits 0 when
  the tree of each has a green `openspec.check` verdict of the current check
  build, the `build/0` of the project's `openspec.check` task, printing one
  line per tree (`gates/FR-066`).

      mix gatehouse.passed precommit <commit>
      mix gatehouse.passed prepush <commit>
      mix gatehouse.passed openspec.check <commit>...
  """
  use Mix.Task

  @ancestors 50

  @impl Mix.Task
  def run(["openspec.check" | commits]) when commits != [] do
    root = Gatehouse.Config.root()
    build = check_build()

    if not Enum.all?(Enum.map(commits, &check_passed?(&1, build, root))),
      do: exit({:shutdown, 1})
  end

  def run(["precommit", commit]) do
    root = Gatehouse.Config.root()

    case precommit_passed(commit, root) do
      {:ok, how} ->
        Mix.shell().info("precommit: passed on #{commit}, #{how}")

      {:error, reason} ->
        Mix.shell().error(
          message("precommit", commit, root) <> if(reason, do: " (#{reason})", else: "")
        )

        exit({:shutdown, 1})
    end
  end

  def run([gate, commit]) do
    root = Gatehouse.Config.root()

    case recorded(gate, commit, root) do
      {:ok, nil} ->
        Mix.shell().info("#{gate}: passed on #{commit}")

      {:ok, worktree} ->
        Mix.shell().info("#{gate}: passed on #{commit}, recorded in #{worktree}")

      {:error, reason} ->
        Mix.shell().error(message(gate, commit, root) <> if(reason, do: " (#{reason})", else: ""))
        exit({:shutdown, 1})
    end
  end

  def run(_argv), do: Mix.raise("Usage: mix gatehouse.passed <gate> <commit>")

  # A ledger row of `gate` for `commit` here or in a sibling worktree
  # (`testing/FR-940`, `testing/FR-1411`): `{:ok, nil | worktree}`.
  defp recorded(gate, commit, root) do
    with false <- Gatehouse.Gates.passed?(gate, commit, root),
         {:error, reason} <- Gatehouse.PassImport.sibling(gate, commit, root) do
      {:error, reason}
    else
      true -> {:ok, nil}
      {:ok, worktree} -> {:ok, worktree}
    end
  end

  # The trunk pre-push reads this (`testing/FR-1190`): a green `precommit`
  # verdict on the commit's tree (`testing/FR-1113`), a `precommit` ledger
  # row, or a recorded `prepush` pass, which runs every precommit step
  # and more (`testing/FR-9158`).
  defp precommit_passed(commit, root) do
    with :none <- precommit_verdict(commit, root),
         {:error, reason} <- recorded("precommit", commit, root),
         {:error, _prepush} <- recorded("prepush", commit, root),
         nil <- passed_ancestor(commit, root) do
      {:error, reason}
    else
      {:verdict, at} -> {:ok, "green verdict #{at} on its tree"}
      {:ok, nil} -> {:ok, "recorded"}
      {:ok, worktree} -> {:ok, "recorded in #{worktree}"}
      ancestor when is_binary(ancestor) -> since_ancestor(commit, ancestor, root)
    end
  end

  # testing/FR-9182: the newest of the commit's last @ancestors ancestors with a precommit pass.
  defp passed_ancestor(commit, root) do
    case git(root, ["rev-list", "--max-count=#{@ancestors}", commit <> "^"]) do
      {out, 0} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.find(&Gatehouse.Gates.passed?("precommit", &1, root))

      _no_parent ->
        nil
    end
  end

  defp since_ancestor(commit, ancestor, root) do
    {out, 0} = git(root, ["diff", "--name-only", ancestor, commit])
    paths = String.split(out, "\n", trim: true)
    {head, _status} = git(root, ["rev-parse", "--verify", "-q", commit <> "^{commit}"])

    cond do
      Enum.all?(paths, &unread?/1) ->
        {:ok,
         "the pass of #{short(ancestor)} stands: #{length(paths)} paths no compile or test reads changed since"}

      Gatehouse.Gates.clean_head(root) == String.trim(head) ->
        run_since(ancestor, root)

      true ->
        {:error,
         "#{short(ancestor)} passed; check out #{commit} clean and run `mix gatehouse.run precommit --since #{ancestor}`"}
    end
  end

  defp unread?(path) do
    not String.contains?("/" <> path, "/priv/gettext/") and
      (String.starts_with?(path, ["openspec/", "docs/"]) or String.ends_with?(path, ".md"))
  end

  defp run_since(ancestor, root) do
    mix = Gatehouse.Config.override(:mix) || System.find_executable("mix") || "mix"
    Mix.shell().info("precommit: the steps whose inputs changed since #{short(ancestor)}")

    case System.cmd(mix, ["gatehouse.run", "precommit", "--since", ancestor],
           cd: root,
           env: [{"MIX_ENV", System.get_env("MIX_ENV") || "test"}],
           into: IO.stream(),
           stderr_to_stdout: true
         ) do
      {_out, 0} -> {:ok, "the steps changed since #{short(ancestor)} green"}
      {_out, status} -> {:error, "the steps changed since #{short(ancestor)} exited #{status}"}
    end
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)

  defp precommit_verdict(commit, root) do
    with {out, 0} <-
           System.cmd("git", ["rev-parse", "--verify", "-q", commit <> "^{tree}"],
             cd: root,
             stderr_to_stdout: true
           ),
         %{"status" => "ok", "at" => at} <-
           Gatehouse.Verdicts.fetch(root, String.trim(out), "precommit") do
      {:verdict, at}
    else
      _ -> :none
    end
  end

  defp check_passed?(commit, build, root) do
    case System.cmd("git", ["rev-parse", "--verify", "-q", commit <> "^{tree}"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        tree = String.trim(out)

        case Gatehouse.Verdicts.fetch(root, tree, "openspec.check") do
          %{"status" => "ok", "source" => ^build, "at" => at} when is_binary(build) ->
            Mix.shell().info(
              "pre-push: openspec.check passed on tree #{short(tree)} (verdict #{at}), not rerun"
            )

            true

          _ ->
            Mix.shell().info("pre-push: no green openspec.check verdict for tree #{short(tree)}")
            false
        end

      _ ->
        Mix.shell().info("pre-push: no tree for #{commit}")
        false
    end
  end

  defp short(tree), do: String.slice(tree, 0, 12)

  defp check_build do
    with task when task != nil <- Mix.Task.get("openspec.check"),
         true <- function_exported?(task, :build, 0) do
      task.build()
    else
      _ -> nil
    end
  end

  defp message(gate, commit, root) do
    case alias_gate(gate) do
      "" -> refusal(gate, commit, Gatehouse.AliasFinding.finding(gate, root))
      alias_note -> refusal(gate, commit, nil) <> alias_note
    end
  end

  defp refusal(gate, commit, nil) do
    "#{gate} has no recorded pass on #{commit}; run `mix #{gate}` on a clean tree at it, or import a pass proven on a loop host with `mix gatehouse.passed.import #{gate} #{commit} --from <ssh-target>:<checkout-path>`, then push again"
  end

  defp refusal(gate, commit, finding) do
    "#{gate} has no recorded pass on #{commit}: #{finding}, run `mix #{gate}` on a clean tree at it, then push again"
  end

  # A gate the product defines as a mix alias records its pass only through
  # its last step (`testing/FR-1286`).
  defp alias_gate(gate) do
    case Gatehouse.AliasCheck.status(Mix.Project.config(), gate) do
      {:missing, how} ->
        ". The `#{gate}` alias of mix.exs #{how}, so no run of it records a pass: " <>
          Gatehouse.AliasCheck.fix(gate)

      :recorded ->
        ". The `#{gate}` alias of mix.exs records it with its last step `gatehouse.passed.record #{gate}`"

      _gatehouse_or_none ->
        ""
    end
  end
end
