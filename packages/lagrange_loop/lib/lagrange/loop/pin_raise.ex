defmodule Lagrange.Loop.PinRaise do
  @moduledoc """
  A raise lane (`platform/FR-317`): moves a consumer's pin of one git
  dependency to its target on the internal mirror the estate names, the
  pin's `git:` URL moved to that mirror, in the lane `lane/pin-DEP-SHORT`
  cut from the base, through the steps `raise`, `deps.get`, `precommit` and
  `hand`. A green lane is committed once with a `Pin-Raise:` trailer and
  pushed under the intake prefix, else queued in the land queue; a red one
  is removed and keeps one `pin-raise:DEP` item. An `after_main` pin is
  raised to the mirror's `main` through `raise`, `deps.get`, `compile` and
  `land`, which pushes the commit onto the base branch leased on the commit
  the lane was cut from (`coding-loop/FR-10014`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Lagrange.Loop.{Config, Git, Inbox, Land, Pin, Worktree}
  alias Lagrange.Loop.Store.Event

  @tail 20
  @message "tmp/lagrange_upgrade_message.txt"
  @mix_env ~w(MIX_ENV MIX_EXS)

  @type step :: %{step: String.t(), result: String.t()}
  @type result ::
          {:handed, %{target: String.t(), branch: String.t(), steps: [step()]}}
          | {:failed, %{target: String.t(), step: String.t(), steps: [step()]}}
          | {:refused, String.t()}

  @doc """
  Raises `root`'s pin of `dep` and records its end as a `pin_raise` event.
  Options: `:to` (the target, default the head `followed/2` names on the
  dependency's mirror), `:base` (default the base ref),
  `:worktrees` (where the lane is added), `:prepare` (default true),
  `:env` (more environment for each step's command) and `:upgrade` (`fn
  dir, sha, env -> {output, status} end`, default `mix lagrange.upgrade SHA
  --json`), which raises `lagrange` and reports its own steps.
  """
  @spec run(Path.t(), String.t(), keyword()) :: result()
  def run(root, dep, opts \\ []) do
    base = opts[:base] || Gatehouse.Base.ref(root)
    {mirror, mode} = estate(root, dep)

    try do
      with {:ok, pin} <- pin(root, base, dep, mirror),
           {:ok, target} <- target(root, dep, pin, opts[:to], mode),
           :ok <- ahead(root, dep, pin, target) do
        raised(root, base, dep, pin, target, Keyword.put(opts, :mode, mode))
      else
        {:refused, message} -> {:refused, message}
      end
    after
      record(root, dep, "ended")
    end
  end

  @doc """
  The internal mirror URL the estate gives for `dep`, and the raise mode it
  gives `root`'s pin of `dep`; `nil` for what it does not name.
  """
  @spec estate(Path.t(), String.t()) :: {String.t() | nil, atom() | nil}
  def estate(root, dep) do
    case Gatehouse.Estate.locate(root) do
      {:ok, %{estate: estate, repo: repo}} ->
        {get_in(estate.repos, [dep, :mirror_url]),
         repo && get_in(estate.repos, [repo, :pins, dep])}

      _ ->
        {nil, nil}
    end
  end

  @doc "Records a `pin_raise` event of `dep` in `state`, `started` or `ended`, with `data`."
  @spec record(Path.t(), String.t(), String.t(), map()) :: :ok
  def record(root, dep, state, data \\ %{}) do
    Ash.create!(
      Event,
      %{
        repo_root: Path.expand(root),
        kind: "pin_raise",
        data: Map.merge(data, %{"dep" => dep, "state" => state})
      },
      action: :record
    )

    :ok
  end

  @doc "The `green` and `main` heads at `url`, read in `dir` by one `git ls-remote`."
  @spec heads(Path.t(), String.t()) :: {:ok, %{String.t() => String.t()}} | {:error, String.t()}
  def heads(dir, url) do
    case Git.run(dir, ["ls-remote", url, "refs/heads/green", "refs/heads/main"]) do
      {:ok, out} ->
        heads =
          for line <- String.split(out, "\n", trim: true),
              [sha, "refs/heads/" <> head] <- [String.split(line, "\t")],
              into: %{},
              do: {head, sha}

        {:ok, heads}

      {:error, {_, out}} ->
        {:error, String.trim(out)}
    end
  end

  @doc "The head a pin of `mode` follows: `main` for `after_main`, else `green` or `main`."
  @spec followed(map(), atom() | nil) :: String.t()
  def followed(_heads, :after_main), do: "main"
  def followed(heads, _mode), do: if(heads["green"], do: "green", else: "main")

  defp pin(root, base, dep, mirror) do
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
            from = url && hd(url)
            moved = if mirror && from && from != mirror, do: from, else: false
            pin = %{exs: exs, entry: entry, ref: ref, sha: sha, url: mirror || lock_url}
            {:ok, Map.put(pin, :moved, moved)}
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

  defp target(_root, _dep, _pin, to, _mode) when is_binary(to), do: {:ok, to}

  defp target(root, dep, pin, nil, mode) do
    case heads(root, pin.url) do
      {:ok, heads} ->
        head = followed(heads, mode)

        case heads[head] do
          nil -> {:refused, "#{pin.url} has no #{head}; #{dep} stays at #{pin.sha}"}
          sha -> {:ok, sha}
        end

      {:error, out} ->
        {:refused, "#{pin.url} could not be read: #{out}"}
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
        name = "pin-#{dep}-#{short}"

        last =
          if opts[:mode] == :after_main,
            do: {"land", fn -> land(root, dir, branch, {base, head}) end},
            else: {"hand", fn -> deliver(root, dir, branch, intake(root), name) end}

        with false <- Enum.any?(steps, &(&1.result == "failed")),
             {:ok, hand} <- hand(dir, dep, pin, target, short, last) do
          handed(root, dep, target, branch, steps ++ [hand])
        else
          true -> failed(root, dir, branch, dep, pin, target, steps)
          {:red, hand} -> failed(root, dir, branch, dep, pin, target, steps ++ [hand])
        end
    end
  end

  defp worktrees(root, opts),
    do: opts[:worktrees] || Path.join(Path.dirname(root), Path.basename(root) <> ".loop")

  defp steps(dir, dep, pin, target, opts) do
    cond do
      opts[:mode] == :after_main -> compiled(dir, dep, pin, target, opts)
      dep == "lagrange" -> upgraded(dir, pin, target, opts)
      true -> generic(dir, dep, pin, target, opts)
    end
  end

  # coding-loop/FR-10014: compile is the only gate, on the pin, not a LAGRANGE_PATH checkout.
  defp compiled(dir, dep, pin, target, opts) do
    env = env(opts)

    run_steps([
      {"raise", fn -> raise_pin(dir, dep, pin, target, env) end},
      {"deps.get", fn -> mix(dir, ["deps.get"], env) end},
      {"compile", fn -> mix(dir, ["compile"], env) end}
    ])
  end

  defp upgraded(dir, pin, target, opts) do
    File.write!(Path.join(dir, "mix.exs"), moved(pin.exs, pin))
    upgrade = opts[:upgrade] || (&upgrade/3)
    {out, status} = upgrade.(dir, target, env(opts))
    steps = upgrade_steps(out)

    cond do
      steps == [] ->
        [failure("lagrange.upgrade", out)]

      status != 0 and not Enum.any?(steps, &(&1.result == "failed")) ->
        steps ++ [failure("lagrange.upgrade", out)]

      true ->
        Enum.map(steps, &attributed(&1, dir))
    end
  end

  defp attributed(%{step: "precommit", result: "failed", output: out} = step, dir) do
    case Lagrange.Loop.MainStatic.outside(
           Lagrange.Loop.Gate.parse(out, 1).findings,
           Git.changed(dir)
         ) do
      nil -> step
      files -> %{step: "precommit", result: "red_main", files: files}
    end
  end

  defp attributed(step, _dir), do: step

  defp generic(dir, dep, pin, target, opts) do
    env = env(opts)

    run_steps([
      {"raise", fn -> raise_pin(dir, dep, pin, target, env) end},
      {"deps.get", fn -> mix(dir, ["deps.get"], env) end},
      {"precommit", fn -> precommit(dir, env) end}
    ])
  end

  defp run_steps(steps) do
    Enum.reduce_while(steps, [], fn {name, fun}, done ->
      case fun.() do
        {_out, 0} -> {:cont, done ++ [%{step: name, result: "ok"}]}
        {:red_main, files} -> {:cont, done ++ [%{step: name, result: "red_main", files: files}]}
        {out, _status} -> {:halt, done ++ [failure(name, out)]}
      end
    end)
  end

  # coding-loop/FR-10187: a precommit red only on files the raise did not touch is main's.
  defp precommit(dir, env) do
    case mix(dir, ["precommit"], env) do
      {out, status} when status != 0 ->
        case attributed(%{step: "precommit", result: "failed", output: out}, dir) do
          %{result: "red_main", files: files} -> {:red_main, files}
          _red -> {out, status}
        end

      green ->
        green
    end
  end

  defp env(opts), do: Enum.map(@mix_env, &{&1, nil}) ++ Keyword.get(opts, :env, [])

  defp raise_pin(dir, dep, pin, target, env) do
    raised = String.replace(pin.entry, ~s("#{pin.ref}"), ~s("#{target}"), global: false)
    exs = String.replace(pin.exs, pin.entry, raised, global: false)
    File.write!(Path.join(dir, "mix.exs"), moved(exs, %{pin | entry: raised}))
    mix(dir, ["deps.update", dep], env)
  end

  # platform/FR-317/S7: the pin's `git:` URL moved to the estate's internal mirror.
  defp moved(exs, %{moved: false}), do: exs

  defp moved(exs, pin) do
    entry = String.replace(pin.entry, ~s("#{pin.moved}"), ~s("#{pin.url}"), global: false)
    String.replace(exs, pin.entry, entry, global: false)
  end

  defp upgrade(dir, sha, env),
    do:
      Lagrange.Loop.Spawn.cmd("mix", ["lagrange.upgrade", sha, "--json"],
        deadline: 3_600_000,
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

  defp mix(dir, args, env),
    do:
      Lagrange.Loop.Spawn.cmd("mix", args,
        cd: dir,
        env: env,
        stderr_to_stdout: true,
        deadline: 3_600_000
      )

  defp failure(step, out), do: %{step: step, result: "failed", output: tail(out)}

  defp tail(out),
    do: out |> String.split("\n", trim: true) |> Enum.take(-@tail) |> Enum.join("\n")

  defp hand(dir, dep, pin, target, short, {step, deliver}) do
    message =
      subject(dir, "Raise the #{dep} pin to #{short}") <>
        "\n\nPin-Raise: #{dep} #{pin.sha}..#{target}\n"

    with {:ok, _} <- Git.run(dir, ["add", "-A"]),
         {:ok, _} <-
           Git.run(dir, ["commit", "-q", "--no-verify", "-m", message], env: Git.runner_env()) do
      deliver.()
    else
      {:error, {_, out}} -> {:red, failure(step, out)}
    end
  end

  defp intake(root), do: Config.load(root)[:land][:intake]

  # coding-loop/FR-10014: onto the base branch on `origin`, leased on the commit it was cut from.
  defp land(root, dir, branch, {base, head}) do
    to = String.replace_prefix(base, "origin/", "")

    with :ok <- Land.mirror(root),
         {:ok, _} <-
           Git.run(root, [
             "push",
             "-q",
             "--force-with-lease=refs/heads/#{to}:#{head}",
             "origin",
             "refs/heads/#{branch}:refs/heads/#{to}"
           ]) do
      _ = Git.run(root, ["worktree", "remove", "--force", dir])
      {:ok, %{step: "land", result: "ok", to: to}}
    else
      {:error, {_, out}} -> {:red, failure("land", out)}
      {:error, :push, detail} -> {:red, failure("land", detail)}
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
