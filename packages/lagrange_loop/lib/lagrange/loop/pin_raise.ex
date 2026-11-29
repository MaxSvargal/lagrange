defmodule Lagrange.Loop.PinRaise do
  @moduledoc """
  A raise lane (`platform/FR-317`): moves a consumer's pin of one git
  dependency to its target in the lane `lane/pin-DEP-SHORT` cut from the
  base, through the steps `raise`, `deps.get`, `precommit` and `hand`. A
  green lane is committed once with a `Pin-Raise:` trailer and pushed under
  the intake prefix, else queued in the land queue; a red one is removed
  and keeps one `pin-raise:DEP` item.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Lagrange.Loop.{Config, Git, Inbox, Land, Pin, Worktree}

  @tail 20
  @message "tmp/lagrange_upgrade_message.txt"
  @mix_env ~w(MIX_ENV MIX_EXS MIX_LOCKFILE MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT)

  @type step :: %{step: String.t(), result: String.t()}
  @type result ::
          {:handed, %{target: String.t(), branch: String.t(), steps: [step()]}}
          | {:failed, %{target: String.t(), step: String.t(), steps: [step()]}}
          | {:refused, String.t()}

  @doc """
  Raises `root`'s pin of `dep`. Options: `:to` (the target, default the
  dependency's `green`, else its `main`), `:base` (default the base ref),
  `:worktrees` (where the lane is added), `:prepare` (default true),
  `:env` (more environment for each step's command) and `:upgrade` (`fn
  dir, sha, env -> {output, status} end`, default `mix lagrange.upgrade SHA
  --json`), which raises `lagrange` and reports its own steps.
  """
  @spec run(Path.t(), String.t(), keyword()) :: result()
  def run(root, dep, opts \\ []) do
    base = opts[:base] || Gatehouse.Base.ref(root)

    with {:ok, pin} <- pin(root, base, dep),
         {:ok, target} <- target(root, dep, pin, opts[:to]),
         :ok <- ahead(root, dep, pin, target) do
      raised(root, base, dep, pin, target, opts)
    else
      {:refused, message} -> {:refused, message}
    end
  end

  defp pin(root, base, dep) do
    exs = text(Git.run(root, ["show", base <> ":mix.exs"]))
    lock = text(Git.run(root, ["show", base <> ":mix.lock"]))

    form =
      "pin it as {:#{dep}, git: URL, ref: SHA} or lagrange_source(git: URL, ref: SHA) (platform/FR-271)"

    case entry(exs, dep) do
      nil ->
        {:refused, "mix.exs on #{base} declares no #{dep}; #{form}"}

      entry ->
        ref = Regex.run(~r/ref:\s*"([^"]+)"/, entry, capture: :all_but_first)
        git = Pin.git(lock, dep)
        url = Regex.run(~r/git:\s*"([^"]+)"/, entry, capture: :all_but_first)

        cond do
          ref == nil and entry =~ ~r/\bpath:/ ->
            {:refused, "mix.exs pins #{dep} by path:, not by a git ref:; #{form}"}

          ref == nil ->
            {:refused, "mix.exs pins #{dep} by no git ref:; #{form}"}

          git == nil and url == nil ->
            {:refused, "neither mix.exs nor mix.lock names the git URL of #{dep}; #{form}"}

          true ->
            [ref] = ref
            {lock_url, locked} = git || {hd(url), ref}
            sha = if String.starts_with?(locked, ref), do: locked, else: ref
            {:ok, %{exs: exs, entry: entry, ref: ref, sha: sha, url: lock_url}}
        end
    end
  end

  defp text({:ok, text}), do: text
  defp text(_), do: ""

  defp entry(exs, dep) do
    case Regex.run(~r/\{:#{Regex.escape(dep)}\s*,[^{}]*\}/, exs) do
      [entry] -> entry
      nil -> nil
    end
  end

  defp target(_root, _dep, _pin, to) when is_binary(to), do: {:ok, to}

  defp target(root, dep, pin, nil) do
    case Git.run(root, ["ls-remote", pin.url, "refs/heads/green", "refs/heads/main"]) do
      {:ok, out} ->
        heads =
          for line <- String.split(out, "\n", trim: true),
              [sha, "refs/heads/" <> head] <- [String.split(line, "\t")],
              into: %{},
              do: {head, sha}

        case heads["green"] || heads["main"] do
          nil -> {:refused, "#{pin.url} has neither green nor main; #{dep} stays at #{pin.sha}"}
          sha -> {:ok, sha}
        end

      {:error, {_, out}} ->
        {:refused, "#{pin.url} could not be read: #{String.trim(out)}"}
    end
  end

  # The dependency's own checkout holds its objects when there is one.
  defp ahead(root, dep, pin, target) do
    deps = Path.join([root, "deps", dep])
    dir = if File.exists?(Path.join(deps, ".git")), do: deps, else: root

    cond do
      match?({:error, _}, Git.run(dir, ["fetch", "-q", "--no-tags", pin.url, target])) ->
        {:refused, "#{target} could not be fetched from #{pin.url}"}

      Git.commit(dir, pin.sha) == nil and
          match?({:error, _}, Git.run(dir, ["fetch", "-q", "--no-tags", pin.url, pin.sha])) ->
        {:refused, "the pin #{dep} #{pin.sha} could not be fetched from #{pin.url}"}

      Git.commit(dir, target) == Git.commit(dir, pin.sha) ->
        {:refused, "#{dep} is pinned at #{pin.sha} already"}

      Git.ancestor?(dir, pin.sha, target) ->
        :ok

      true ->
        {:refused,
         "#{target} is not a descendant of the pin #{dep} #{pin.sha}; nothing is raised"}
    end
  end

  defp raised(root, base, dep, pin, target, opts) do
    target = Git.commit(root, target) || target
    short = String.slice(target, 0, 8)
    branch = "lane/pin-#{dep}-#{short}"
    dir = Path.join(worktrees(root, opts), "pin-#{dep}-#{short}")
    head = Git.run!(root, ["rev-parse", base <> "^{commit}"])
    _ = Git.run(root, ["worktree", "remove", "--force", dir])
    _ = Git.run(root, ["branch", "-D", branch])

    case Worktree.create(root, dir, branch, head, prepare: Keyword.get(opts, :prepare, true)) do
      {:error, reason} ->
        failed(root, dir, branch, dep, pin, target, [failure("raise", inspect(reason))])

      _created ->
        steps = steps(dir, dep, pin, target, opts)

        with false <- Enum.any?(steps, &(&1.result == "failed")),
             {:ok, hand} <- hand(root, dir, branch, dep, pin, target, short) do
          handed(root, dep, target, branch, steps ++ [hand])
        else
          true -> failed(root, dir, branch, dep, pin, target, steps)
          {:red, hand} -> failed(root, dir, branch, dep, pin, target, steps ++ [hand])
        end
    end
  end

  defp worktrees(root, opts),
    do: opts[:worktrees] || Path.join(Path.dirname(root), Path.basename(root) <> ".loop")

  defp steps(dir, "lagrange", _pin, target, opts) do
    upgrade = opts[:upgrade] || (&upgrade/3)
    {out, status} = upgrade.(dir, target, env(opts))
    steps = upgrade_steps(out)

    cond do
      steps == [] ->
        [failure("lagrange.upgrade", out)]

      status != 0 and not Enum.any?(steps, &(&1.result == "failed")) ->
        steps ++ [failure("lagrange.upgrade", out)]

      true ->
        steps
    end
  end

  defp steps(dir, dep, pin, target, opts) do
    env = env(opts)

    Enum.reduce_while(
      [
        {"raise", fn -> raise_pin(dir, dep, pin, target, env) end},
        {"deps.get", fn -> mix(dir, ["deps.get"], env) end},
        {"precommit", fn -> mix(dir, ["precommit"], env) end}
      ],
      [],
      fn {name, fun}, done ->
        case fun.() do
          {_out, 0} -> {:cont, done ++ [%{step: name, result: "ok"}]}
          {out, _status} -> {:halt, done ++ [failure(name, out)]}
        end
      end
    )
  end

  defp env(opts), do: Enum.map(@mix_env, &{&1, nil}) ++ Keyword.get(opts, :env, [])

  defp raise_pin(dir, dep, pin, target, env) do
    raised = String.replace(pin.entry, ~s("#{pin.ref}"), ~s("#{target}"), global: false)

    File.write!(
      Path.join(dir, "mix.exs"),
      String.replace(pin.exs, pin.entry, raised, global: false)
    )

    mix(dir, ["deps.update", dep], env)
  end

  defp upgrade(dir, sha, env),
    do:
      System.cmd("mix", ["lagrange.upgrade", sha, "--json"],
        cd: dir,
        env: env,
        stderr_to_stdout: true
      )

  # The steps of `mix lagrange.upgrade --json`, its last line holding them.
  defp upgrade_steps(out) do
    out
    |> String.split("\n", trim: true)
    |> Enum.reverse()
    |> Enum.find_value([], fn line ->
      case JSON.decode(line) do
        {:ok, %{"steps" => steps}} when is_list(steps) -> Enum.map(steps, &upgrade_step/1)
        _ -> nil
      end
    end)
  end

  defp upgrade_step(%{"step" => step, "result" => "failed"} = s),
    do: failure(step, s["output"] || "")

  defp upgrade_step(%{"step" => step, "result" => result}), do: %{step: step, result: result}

  defp mix(dir, args, env), do: System.cmd("mix", args, cd: dir, env: env, stderr_to_stdout: true)

  defp failure(step, out), do: %{step: step, result: "failed", output: tail(out)}

  defp tail(out),
    do: out |> String.split("\n", trim: true) |> Enum.take(-@tail) |> Enum.join("\n")

  defp hand(root, dir, branch, dep, pin, target, short) do
    message =
      subject(dir, "Raise the #{dep} pin to #{short}") <>
        "\n\nPin-Raise: #{dep} #{pin.sha}..#{target}\n"

    with {:ok, _} <- Git.run(dir, ["add", "-A"]),
         {:ok, _} <-
           Git.run(dir, ["commit", "-q", "--no-verify", "-m", message], env: Git.runner_env()) do
      deliver(root, dir, branch, Config.load(root)[:land][:intake], "pin-#{dep}-#{short}")
    else
      {:error, {_, out}} -> {:red, failure("hand", out)}
    end
  end

  # The message `mix lagrange.upgrade` wrote, else `default`; the file is not committed.
  defp subject(dir, default) do
    file = Path.join(dir, @message)
    text = with {:ok, text} <- File.read(file), do: String.trim(text)
    File.rm(file)
    if is_binary(text) and text != "", do: text, else: default
  end

  defp deliver(root, dir, branch, nil, _name) do
    case Queue.enqueue(root, branch, lane: dir) do
      {:ok, _entry} -> {:ok, %{step: "hand", result: "ok", to: "the land queue"}}
      {:error, message} -> {:red, failure("hand", message)}
    end
  end

  defp deliver(root, dir, branch, intake, name) do
    with :ok <- Land.mirror(root),
         {:ok, _} <-
           Git.run(root, [
             "push",
             "-q",
             "origin",
             "refs/heads/#{branch}:refs/heads/#{intake}#{name}"
           ]) do
      _ = Git.run(root, ["worktree", "remove", "--force", dir])
      {:ok, %{step: "hand", result: "ok", to: intake <> name}}
    else
      {:error, {_, out}} -> {:red, failure("hand", out)}
      {:error, :push, detail} -> {:red, failure("hand", detail)}
    end
  end

  defp handed(root, dep, target, branch, steps) do
    close(root, key(dep))
    {:handed, %{target: target, branch: branch, steps: steps}}
  end

  defp failed(root, dir, branch, dep, pin, target, steps) do
    _ = Git.run(root, ["worktree", "remove", "--force", dir])
    _ = Git.run(root, ["branch", "-D", branch])
    %{step: step} = failure = Enum.find(steps, &(&1.result == "failed"))
    output = failure[:output] || ""

    reason =
      "raising #{dep} from #{pin.sha} to #{target} failed at #{step}; the pin stays. " <>
        "Fix it, then run mix lagrange.loop raise #{dep} --to #{target}\n" <> output

    data = %{"dep" => dep, "target" => target, "step" => step, "output" => output}

    Inbox.open(root, %{
      kind: "question",
      addressee: "orchestrator",
      reason: reason,
      key: key(dep),
      data: data
    })

    Inbox.revise(root, key(dep), reason)
    {:failed, %{target: target, step: step, steps: steps}}
  end

  defp key(dep), do: "pin-raise:" <> dep

  defp close(root, key) do
    keep = for item <- Inbox.rows(root), is_binary(item.key), item.key != key, do: item.key
    Inbox.close(root, key, keep)
  end
end
