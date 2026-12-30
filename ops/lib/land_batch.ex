defmodule Ops.Land.Batch do
  @moduledoc """
  One command from lane heads to `main` (`coding-loop/FR-359`): the plan of
  `Ops.Land.Plan`, then for each batch a throwaway detached worktree where
  the lanes merge, the generated files are rewritten
  (`Gatehouse.MergeDrivers.regenerate/3`), no real agent turn runs
  (`coding-loop/FR-1972`), and the prepush is queued as a heavy run and waited on by id
  (`Ops.Land.Queue`). Only the waited run's exit status is the verdict.

  A green head's pass is imported into the caller's checkout by tree
  (`testing/FR-1233`). With `:push`, `main` and `green` move to it in one
  atomic push leased on the values read before the merge; when that lease
  fails, the moved `origin/main` is merged into the head and proved once
  more, and a second failed lease stops the landing naming both heads.

  A red batch of more than one lane is bisected as `testing/FR-1221` says:
  its first half, then its second, down to one lane, which is named with
  its failed steps. Each batch builds on the head the one before it proved.
  Every git step runs with `-C` on the throwaway tree or on the repository,
  so the caller's work tree, index and branch never change.

  Between the merge and the enqueue it runs the product's derived checks
  (`coding-loop/FR-440`), lowest cap first: `derived:` in `.gatehouse.exs` is a
  list of `[name:, check:, fix:, kind:, cap_seconds:]`, `check:` and `fix:`
  each a command and its arguments, `cap_seconds:` 60 by default. A red
  `:regenerable` check runs its fix, commits the output as `Regenerate NAME`
  and checks again; any other red stops the landing with the fix to run. A
  check past its cap is printed as `unchecked` and stops nothing.
  """

  alias Gatehouse.{Child, Config, MergeDrivers}
  alias Gatehouse.OpenSpec.LaneNew
  alias Gatehouse.OpenSpec.Metrics.Landed
  alias Gatehouse.PassImport
  alias Ops.Land
  alias Ops.Land.{Plan, Queue}

  @type outcome :: %{
          head: String.t(),
          landed: [String.t()],
          culprits: [{String.t(), String.t()}],
          refused: [{String.t(), [String.t()]}],
          pushed: boolean(),
          push: String.t() | nil
        }

  @doc """
  Lands `branches` from checkout `root`. Options: `:batch` (the name,
  default the first branch's last segment), `:push`, `:mix` (the
  executable, default `mix`), `:env` (extra environment for every step),
  `:dir` (the throwaway tree, default `<repo>-wt/batch-NAME`), `:from` (the
  `Gatehouse.PassImport` remote that holds the pass, default the throwaway
  tree), and `:enqueue` and `:wait` (the heavy-run queue, default
  `Ops.Land.Queue`).
  """
  @spec run(Path.t(), [String.t()], keyword()) :: {:ok, outcome()} | {:error, String.t()}
  def run(root, [first | _] = branches, opts \\ []) do
    name = opts[:batch] || Path.basename(first)
    mix = opts[:mix] || "mix"

    ctx = %{
      root: root,
      name: name,
      dir: Path.expand(opts[:dir] || LaneNew.default_dir(root, "batch-" <> name)),
      env: Land.env(opts),
      mix: mix,
      push?: opts[:push] == true,
      from: opts[:from],
      enqueue: opts[:enqueue] || (&Queue.enqueue(&1, &2, &3, mix)),
      wait: opts[:wait] || (&Queue.wait(&1, &2, &3, mix))
    }

    # A fresh clone names no hooks (`landing/FR-010`).
    Gatehouse.Githooks.install(root)

    with {:ok, plan} <- Plan.run(root, branches, env: ctx.env),
         {:ok, state} <- batches(ctx, plan) do
      remove(ctx)
      outcome = outcome(ctx, plan, state)
      if outcome.pushed, do: Land.prune(root, outcome.landed)
      {:ok, outcome}
    end
  end

  @doc "The outcome as the lines a person reads."
  @spec format(outcome()) :: String.t()
  def format(outcome) do
    landed = if outcome.landed == [], do: "none", else: Enum.join(outcome.landed, " ")
    culprits = for {lane, findings} <- outcome.culprits, do: "red: #{lane}\n#{indent(findings)}"

    refused =
      for {lane, paths} <- outcome.refused, do: "refused: #{lane} in #{Enum.join(paths, ", ")}"

    push = if outcome.push, do: ["push with:\n  " <> outcome.push], else: []
    pushed = if outcome.pushed, do: ["pushed main and green to #{outcome.head}"], else: []

    Enum.join(
      ["landed: #{landed} at #{outcome.head}"] ++ culprits ++ refused ++ push ++ pushed,
      "\n"
    )
  end

  defp batches(ctx, plan) do
    main = rev(ctx.root, "origin/main")

    start = %{
      head: main,
      main: main,
      green: rev(ctx.root, "origin/green"),
      landed: [],
      culprits: []
    }

    Enum.reduce_while(plan.batches, {:ok, start}, fn lanes, {:ok, state} ->
      case land(ctx, state, lanes) do
        {:ok, state} -> {:cont, {:ok, state}}
        error -> {:halt, error}
      end
    end)
  end

  defp outcome(ctx, plan, state) do
    push =
      if not ctx.push? and state.landed != [],
        do:
          Enum.join(["git", "-C", ctx.root | push_args(state.head, state.main, state.green)], " ")

    %{
      head: state.head,
      landed: state.landed,
      culprits: Enum.reverse(state.culprits),
      refused: plan.refused,
      pushed: ctx.push? and state.landed != [],
      push: push
    }
  end

  defp land(ctx, state, lanes) do
    case prove(ctx, state.head, lanes) do
      {:green, head} ->
        advance(ctx, state, lanes, head)

      {:red, findings} when length(lanes) == 1 ->
        {:ok, %{state | culprits: [{hd(lanes), findings} | state.culprits]}}

      {:red, _findings} ->
        {first, second} = Enum.split(lanes, div(length(lanes), 2))
        with {:ok, state} <- land(ctx, state, first), do: land(ctx, state, second)

      {:error, _} = error ->
        error
    end
  end

  defp advance(ctx, state, lanes, head) do
    landed = %{state | head: head, landed: state.landed ++ lanes}

    if ctx.push? do
      case push(ctx, head, state) do
        :ok -> {:ok, %{landed | main: head, green: head}}
        :moved -> again(ctx, state, lanes, head)
        error -> error
      end
    else
      {:ok, landed}
    end
  end

  defp again(ctx, state, lanes, first) do
    moved = %{state | main: rev(ctx.root, "origin/main"), green: rev(ctx.root, "origin/green")}

    case proceed(ctx, first, ["origin/main"]) do
      {:green, head} ->
        case push(ctx, head, moved) do
          :ok ->
            {:ok, %{moved | head: head, main: head, green: head, landed: state.landed ++ lanes}}

          :moved ->
            {:error,
             "main moved twice while landing #{Enum.join(lanes, " ")}: origin/main went from " <>
               "#{state.main} to #{moved.main}, then to #{rev(ctx.root, "origin/main")}; " <>
               "this batch's head is #{head}; nothing pushed.\nfix: run this command again"}

          error ->
            error
        end

      {:red, findings} ->
        {:error,
         "after main moved to #{moved.main}, the batch #{Enum.join(lanes, " ")} is red; " <>
           "nothing pushed:\n" <> findings}

      error ->
        error
    end
  end

  defp prove(ctx, base, lanes) do
    with :ok <- tree(ctx, base), do: proceed(ctx, base, lanes)
  end

  defp proceed(ctx, before, merges) do
    with :ok <- merge(ctx, merges),
         :ok <- regenerate(ctx, before),
         :ok <- Land.deps(ctx.mix, ctx.dir, before, ctx.env),
         :ok <- derived(ctx, merges),
         head = rev(ctx.dir, "HEAD"),
         :ok <- git(ctx.root, ["branch", "-f", "batch/" <> ctx.name, head], ctx.env, "git branch") do
      prepush(ctx, head)
    end
  end

  defp derived(ctx, merges) do
    :derived
    |> Config.get([], ctx.dir)
    |> Enum.map(&Map.new(Keyword.validate!(&1, [:name, :check, :fix, :kind, cap_seconds: 60])))
    |> Enum.sort_by(& &1.cap_seconds)
    |> Enum.reduce_while(:ok, fn check, :ok ->
      case derive(ctx, check) do
        :ok ->
          {:cont, :ok}

        {:red, out} ->
          {:halt,
           {:error,
            "the derived check #{check.name} is red after merging #{Enum.join(merges, " ")}; " <>
              "no prepush was queued:\n#{String.trim(out)}\n" <>
              "fix: run `#{Enum.join(check.fix, " ")}` in the lane, commit its output, " <>
              "then run this command again"}}
      end
    end)
  end

  defp derive(ctx, %{kind: :regenerable} = check) do
    with {:red, _} <- check(ctx, check), :ok <- fix(ctx, check), do: check(ctx, check)
  end

  defp derive(ctx, check), do: check(ctx, check)

  defp check(ctx, check) do
    case command(ctx, check.check, deadline_ms: check.cap_seconds * 1000, hang_ms: 0) do
      {_, 0, _} ->
        :ok

      {_, _, %{ended_by: :timeout}} ->
        Mix.shell().info("#{check.name}: unchecked, not finished in #{check.cap_seconds} s")

      {out, _, _} ->
        {:red, out}
    end
  end

  defp fix(ctx, check) do
    env = ctx.env ++ [{"GATEHOUSE_ACTOR", "runner"}]

    with {_, 0, _} <- command(ctx, check.fix, []),
         {_, 0} <- cmd(ctx.dir, ["add", "-A"], env),
         {_, 1} <- cmd(ctx.dir, ["diff", "--cached", "--quiet"], env),
         {_, 0} <- cmd(ctx.dir, ["commit", "-q", "-m", "Regenerate #{check.name}"], env) do
      :ok
    else
      {_, 0} -> :ok
      {out, _} -> {:red, out}
      {out, _, _} -> {:red, out}
    end
  end

  defp command(ctx, [exe | args], opts) do
    exe
    |> Child.open(args, [cd: ctx.dir, env: Land.child_env(ctx.env)] ++ opts)
    |> Child.collect()
  end

  defp prepush(ctx, head) do
    with {:ok, id} <- ctx.enqueue.(ctx.dir, ["mix", "check"], ctx.env) do
      case ctx.wait.(ctx.dir, id, ctx.env) do
        {:ok, 0, _tail} -> with :ok <- record_pass(ctx, head), do: {:green, head}
        {:ok, status, tail} -> {:red, "heavy run #{id} exited #{status}:\n" <> tail}
        {:error, message} -> {:error, "waiting on heavy run #{id} failed: #{message}"}
      end
    end
  end

  defp record_pass(ctx, head) do
    {remote, opts} =
      case ctx.from do
        nil -> {%{target: "batch-" <> ctx.name, path: ctx.dir}, [runner: &read_local/2]}
        remote -> {remote, []}
      end

    case PassImport.import_pass("prepush", head, remote, ctx.root, opts) do
      {:ok, _} ->
        :ok

      {:error, message} ->
        {:error, "the prepush of #{head} passed, but its import failed: " <> message}
    end
  end

  defp read_local(_target, path) do
    case File.read(path) do
      {:ok, text} -> {:ok, text}
      {:error, reason} -> {:error, inspect(reason)}
    end
  end

  defp push(ctx, head, state) do
    case cmd(ctx.root, push_args(head, state.main, state.green), [Land.keepalive() | ctx.env]) do
      {_, 0} ->
        with {:error, line} <- Landed.record(ctx.root, state.main, head),
             do: Mix.shell().error(line)

        :ok

      {out, _} ->
        with :ok <- fetch(ctx) do
          if rev(ctx.root, "origin/main") == state.main and
               rev(ctx.root, "origin/green") == state.green,
             do:
               {:error,
                "the push of #{head} failed, and main and green did not move:\n" <>
                  String.trim(out)},
             else: :moved
        end
    end
  end

  defp push_args(head, main, green) do
    leases =
      for {ref, sha} <- [main: main, green: green],
          sha != nil,
          do: "--force-with-lease=refs/heads/#{ref}:#{sha}"

    ["push", "--atomic" | leases] ++
      ["origin", "#{head}:refs/heads/main", "#{head}:refs/heads/green"]
  end

  defp tree(ctx, base) do
    remove(ctx)
    File.mkdir_p!(Path.dirname(ctx.dir))

    with :ok <-
           git(
             ctx.root,
             ["worktree", "add", "-q", "--detach", ctx.dir, base],
             ctx.env,
             "git worktree add"
           ) do
      LaneNew.clone_in(ctx.root, ctx.dir)
      LaneNew.node_modules(ctx.root, ctx.dir, ctx.env)
    end
  end

  defp remove(ctx) do
    if File.exists?(ctx.dir) do
      cmd(ctx.root, ["worktree", "remove", "--force", ctx.dir], ctx.env)
      File.rm_rf!(ctx.dir)
    end

    cmd(ctx.root, ["worktree", "prune"], ctx.env)
  end

  defp merge(ctx, refs) do
    Enum.reduce_while(refs, :ok, fn ref, :ok ->
      case cmd(ctx.dir, ["merge", "--no-edit", ref], ctx.env) do
        {_, 0} ->
          {:cont, :ok}

        {out, _} ->
          cmd(ctx.dir, ["merge", "--abort"], ctx.env)
          {:halt, {:red, "#{ref} does not merge with the batch:\n" <> String.trim(out)}}
      end
    end)
  end

  defp regenerate(ctx, before) do
    case MergeDrivers.regenerate(ctx.dir, before, ctx.env) do
      :ok -> :ok
      {_red_or_lost, message} -> {:red, message}
    end
  end

  defp fetch(ctx),
    do:
      git(
        ctx.root,
        ["fetch", "--prune", "origin", "+refs/heads/*:refs/remotes/origin/*"],
        ctx.env,
        "fetch origin"
      )

  defp rev(dir, ref) do
    case cmd(dir, ["rev-parse", "--verify", "-q", ref <> "^{commit}"], []) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp indent(text), do: text |> String.split("\n") |> Enum.map_join("\n", &("  " <> &1))

  defp git(dir, args, env, step) do
    case cmd(dir, args, env) do
      {_, 0} -> :ok
      {out, _} -> {:error, "#{step} failed in #{dir}:\n" <> String.trim(out)}
    end
  end

  defp cmd(dir, args, env),
    do: System.cmd("git", ["-C", dir | args], env: env, stderr_to_stdout: true)
end
