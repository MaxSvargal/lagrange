defmodule Mix.Tasks.Lagrange.Upgrade do
  use Boundary, classify_to: LagrangeGen
  @example "mix lagrange.upgrade e10b9f07bbb3fdd79ca7b8d6e7ce94bba3c3f21b"
  @moduledoc """
  Moves the product's Lagrange pin to a ref in one command (`platform/FR-075`):
  rewrites the `ref:` of `{:lagrange, git: ...}` or
  `{:lagrange, lagrange_source(git: ...)}` in `mix.exs`, runs
  `mix deps.update lagrange`, then `mix deps.get`, so the lock takes the
  dependencies the new ref's packages pin (`platform/FR-105`); before each, an entry
  of the product's `mix.lock` takes the new ref's `mix.lock` entry for a dependency
  the product's `mix.exs` files do not declare, and an entry for one it declares moves up
  to that lock's version when the product's requirement allows it (`platform/FR-108`), then
  `mix <package>.upgrade <old> <new> --yes`
  for each package the product uses that ships one keyed by ref at the new
  ref (not by version, as `lagrange_gen.upgrade` is), then
  `mix lagrange.host.playbook` when the product's `site.yml` is the generated one
  (`deployment/FR-095`), then `mix usage_rules.sync --yes` in `dev` when `mix.exs` holds a
  `usage_rules:` config (`platform/FR-075`), then `mix gatehouse.openspec.skills` for the agents
  whose skill copies `.gatehouse/skills.json` records (`platform/FR-381`), then, for a product
  with `docker/sandbox-prewarm`,
  carries the product lock's newer versions into that prebuilt lock and runs
  `mix lagrange_gen.prewarm.lock --write` (`platform/FR-108`), then moves the pins of the
  product's `mise.toml` to the new ref's, keeping the product's own tools
  (`platform/FR-335`), then `mix precommit`, and writes the commit message to
  `tmp/lagrange_upgrade_message.txt`: the new ref, `git log --oneline` between
  the refs over the product's packages and the CHANGELOG lines they added.
  It does not commit, and exits non-zero when a step fails. Before the pin it reads the new
  ref's packages and stops, writing nothing, when the product's `mix.exs` restates a pinned
  dependency one of them declares (`platform/FR-105`); a restated hex range is reported. The
  packages are `LagrangeGen.RestatedDeps.framework/2` at the new ref, the set the gate's
  `restated deps` step reads (`platform/FR-131`). An
  upgrader that cannot finish fails, naming each place it left by file and line
  (`platform/FR-090`). When any step fails, `precommit` included, it puts every tracked and
  untracked file of the product back as the run found it, removes the files the run added and puts
  `deps/lagrange` back at the old ref (`platform/FR-349`); it saves the tree the run wrote under
  `refs/lagrange/upgrade/<new8>` and prints each restored path and the ref. Outside git only
  `mix.exs` and `mix.lock` are restored. Running it again applies every step; `--from <ref>` names the ref the
  product's sources were last upgraded from, for a product whose pin moved without
  its upgraders.

  The framework checkout is `LAGRANGE_PATH` when set, else `deps/lagrange`;
  `mix deps.update lagrange` fetches the ref from it rather than the pin's
  `git:` URL; a `LAGRANGE_PATH` ref must be on one of its branches. The
  fetching steps run with `LAGRANGE_PATH` unset, so a root pin written as
  `{:lagrange, lagrange_source(git: ..., ref: ...)}` is the git pin that
  `mix.lock` records (`platform/FR-271`). Before it
  writes anything, it refuses a ref that no branch or tag of the pin's URL holds,
  read with `git ls-remote` and never through that redirect, naming the push to
  make, and refuses when the URL cannot be read (`platform/FR-272`). A ref that the
  framework checkout's `origin/main` does not hold is reported as a warning naming the
  branches that hold it, and the bump goes on (`platform/FR-277`). Before the
  first fetch, a `deps` or `_build` that links elsewhere is replaced by a copy.
  Once the pin has moved and `deps.get` has fetched the new ref, the task hands
  off when the new ref's task accepts
  `--handed-off` (`platform/FR-130`): it runs that task with `--from` and
  `--handed-off`, which finishes the bump from the new ref's code and leaves the
  restore to this run, so a fix to the task applies on the bump that takes it.
  When that run fails, this one restores the tree as above. A bump to a ref whose task lacks the flag runs here.
  `--dry-run` writes nothing: it prints the pin's diff, each row the packages'
  `api.snapshot` files drop between the refs that a product file names, with
  those files and whether an upgrader's `covers:` lists it (`platform/FR-100`),
  the upgraders it would run and the message. `--json` prints the steps and their results as JSON, a failed
  step with the output it would otherwise have printed. Across a raise of the
  extension contract's major version, both print each `Breaking` entry with an
  `Affects:` line that lagrange_resource's changelog adds between the refs and
  that names a callback the product implements (`platform/FR-269`).

  ```bash
  #{@example}
  ```
  """
  @moduledoc tier: :public
  @shortdoc "Moves the product's Lagrange pin to a ref"

  use Mix.Task

  alias LagrangeGen.{FrameworkPin, RestatedDeps, UpgradeImpact}

  @message "tmp/lagrange_upgrade_message.txt"
  @width 68
  @child_env ~w(PATH MIX_ENV MIX_TARGET MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE LAGRANGE_PATH)
  @pin ~r/(\{:lagrange,[^}]*?\bref:\s*")([^"]+)(")/s
  @url ~r/\{:lagrange,[^}]*?\b(git|github):\s*"([^"]+)"/s
  @generated "# Generated by `mix lagrange.host.playbook`"
  @skills_config ~r/\busage_rules:/
  @skills_env [{"MIX_ENV", "dev"}, {"MIX_BUILD_PATH", nil}]
  @copies "gatehouse.openspec.skills"
  @prebuilt "docker/sandbox-prewarm"
  @step_timeout 600
  @fetching ~w(deps.update deps.get restore)
  @linked ~w(deps _build)
  @packages Path.expand("../../../..", __DIR__)
  @git_env [
    {"GIT_TERMINAL_PROMPT", "0"},
    {"GIT_HTTP_LOW_SPEED_LIMIT", "1000"},
    {"GIT_HTTP_LOW_SPEED_TIME", "60"}
  ]

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  # The in-process entry (`testing/FR-1335`): `root:` is the product
  # directory (default the working directory), `shell:` the Mix shell the
  # report goes to (default `Mix.shell/0`). Every file is read under the
  # root, every command starts there, and the environment and executables
  # come from `LagrangeApp.Env`, so the node's working directory, shell and
  # OS environment stay as they were.
  @doc false
  @spec run([String.t()], keyword()) :: term()
  def run(argv, options) do
    Process.put({__MODULE__, :root}, Path.expand(Keyword.get(options, :root, File.cwd!())))
    Process.put({__MODULE__, :shell}, Keyword.get(options, :shell, Mix.shell()))

    {opts, ref} =
      case OptionParser.parse(argv,
             strict: [
               dry_run: :boolean,
               json: :boolean,
               from: :string,
               handed_off: :boolean,
               step_timeout: :integer
             ]
           ) do
        {opts, [ref], []} ->
          {opts, ref}

        _other ->
          Mix.raise(
            "Usage: mix lagrange.upgrade <ref> [--from <ref>] [--dry-run] [--json] [--step-timeout SECONDS]"
          )
      end

    for given <- [ref | List.wrap(opts[:from])],
        not (given =~ ~r/^[\w.\/-]+$/),
        do: Mix.raise("Not a git ref: #{inspect(given)}")

    Process.put(:step_timeout, Keyword.get(opts, :step_timeout, @step_timeout))
    mix_exs = File.read!(at("mix.exs"))

    old =
      case Regex.run(@pin, mix_exs) do
        [_pin, _head, old, _tail] -> old
        nil -> Mix.raise(~s|mix.exs pins no {:lagrange, lagrange_source(git: ..., ref: "...")}|)
      end

    unless commit?(ref), do: git(["fetch", "--quiet", "origin"])

    unless commit?(ref),
      do:
        Mix.raise(
          "#{checkout()} has no ref #{ref}, and fetching its origin did not bring it. " <>
            "Fetch or commit #{ref} into that checkout, or set LAGRANGE_PATH to a checkout that has it."
        )

    unless fetchable?(ref),
      do:
        Mix.raise(
          "#{ref} is on no branch of #{checkout()}, and Mix fetches only branches from it. " <>
            "Run `git -C #{checkout()} branch <name> #{ref}`, then run this task again."
        )

    pushed!(mix_exs, ref)
    from = opts[:from] || old

    if opts[:from] && !commit?(from),
      do: Mix.raise("#{checkout()} has no ref #{from}, so --from cannot start there.")

    restated = restated(ref)

    steps =
      cond do
        restated.result == "failed" -> [restated]
        opts[:dry_run] -> plan(old, from, ref)
        true -> upgrade(mix_exs, old, from, ref, opts)
      end

    steps = if restated.result == "reported", do: [restated | steps], else: steps
    steps = if opts[:handed_off], do: steps, else: framework_pin(ref) ++ steps

    report(steps, opts[:json])
    if Enum.any?(steps, &(&1.result == "failed")), do: exit({:shutdown, 1})
  end

  # platform/FR-277: a ref the framework's origin/main does not hold is reported, and the
  # bump goes on.
  defp framework_pin(ref) do
    case FrameworkPin.check(checkout(), ref) do
      {:ok, _note} ->
        []

      {:off_main, branches, note} ->
        [
          %{
            step: "framework pin",
            result: "reported",
            output: "warning: " <> FrameworkPin.message(ref, branches, note)
          }
        ]
    end
  end

  defp upgrade(mix_exs, old, from, new, opts) do
    quiet? = opts[:json]
    lock = File.read(at("mix.lock"))
    saved = if opts[:handed_off], do: nil, else: snapshot()
    File.write!(at("mix.exs"), Regex.replace(@pin, mix_exs, "\\g{1}#{new}\\g{3}", global: false))
    pin = if opts[:handed_off], do: [], else: [%{step: "pin", from: old, to: new, result: "ok"}]
    pin = links(true) ++ pin
    env = from_checkout(mix_exs)
    follow_lock(new)
    update = step("deps.update", ["deps.update", "lagrange"], quiet?, env)

    deps =
      if update.result == "ok" do
        follow_lock(new)
        [update, step("deps.get", ["deps.get"], quiet?, env)]
      else
        [update]
      end

    {steps, finish?} =
      cond do
        failed?(deps) ->
          {pin ++ deps, false}

        old != new and hands_off?(new) ->
          {pin ++ deps ++ hand_off(from, new, quiet?, env), false}

        true ->
          upgraders =
            for package <- upgraders(new),
                do: step("#{package}.upgrade", ["#{package}.upgrade", from, new, "--yes"], quiet?)

          {pin ++ deps ++ upgraders, not failed?(upgraders)}
      end

    steps = if finish?, do: finish(steps, from, new, quiet?), else: steps

    if failed?(steps) and !opts[:handed_off],
      do: steps ++ [restore(mix_exs, lock, saved, old, new, quiet?, env)],
      else: steps
  end

  # platform/FR-272: a `deps` or `_build` linked to another checkout becomes a
  # copy of its own before the first fetching step, so the bump writes only this
  # checkout; `replace?` false only reports it.
  defp links(replace?) do
    for name <- @linked, {:ok, target} <- [File.read_link(at(name))] do
      shared = resolved(at(name))

      if replace? do
        if shared, do: own(shared, name), else: File.rm!(at(name))
      end

      %{
        step: "unlink #{name}",
        result: if(replace?, do: "ok", else: "planned"),
        output:
          if(shared,
            do:
              "#{name} linked to #{shared}; the bump runs in a copy of its own, and #{shared} is left as it was.",
            else:
              "#{name} linked to #{Path.expand(target, root())}, which does not exist; the link is removed."
          )
      }
    end
  end

  defp resolved(link) do
    case System.cmd(executable("sh"), ["-c", ~s(cd -P "$1" 2>/dev/null && pwd), "sh", link]) do
      {dir, 0} -> String.trim(dir)
      _missing -> nil
    end
  end

  # The clone script may lie behind the link it replaces, so the copy is made first.
  defp own(shared, name) do
    staged = at(".lagrange-upgrade-#{System.pid()}")

    try do
      case System.cmd(clone_tree(), [shared, Path.join(staged, name)], stderr_to_stdout: true) do
        {_, 0} -> :ok
        {out, _} -> Mix.raise("could not copy #{shared} to #{at(name)}: #{String.trim(out)}")
      end

      File.rm!(at(name))
      File.rename!(Path.join(staged, name), at(name))
    after
      File.rm_rf!(staged)
    end
  end

  defp clone_tree do
    script = "gatehouse/priv/bin/gatehouse-clone-tree"
    paths = [Path.join(@packages, script), Path.join([checkout(), "packages", script])]

    Enum.find(paths, &File.exists?/1) ||
      Mix.raise("gatehouse's clone script is at none of " <> Enum.join(paths, ", "))
  end

  defp failed?(steps), do: Enum.any?(steps, &(&1.result == "failed"))

  # The new ref's task accepts `--handed-off` (`platform/FR-130`).
  defp hands_off?(ref), do: knows?(ref, "handed_off")

  # ⚠️ The new ref's task declares `option`; a ref older than the option would refuse the flag.
  defp knows?(ref, option),
    do:
      match?(
        {:ok, _},
        git([
          "grep",
          "-q",
          "-e",
          option,
          ref,
          "--",
          "packages/*/lib/mix/tasks/lagrange.upgrade.ex"
        ])
      )

  defp hand_off(from, new, quiet?, env) do
    args =
      ["lagrange.upgrade", new, "--from", from, "--handed-off"] ++
        if(knows?(new, "step_timeout"),
          do: ["--step-timeout", to_string(Process.get(:step_timeout, @step_timeout))],
          else: []
        ) ++
        if(quiet?, do: ["--json"], else: [])

    handed = %{step: "lagrange.upgrade", from: from, to: new}

    case shell(Enum.join(["mix" | args], " "), quiet?, child_env() ++ env, 0) do
      {nil, 0} ->
        [Map.put(handed, :result, "ok")]

      {nil, status} ->
        [Map.merge(handed, %{result: "failed", exit: status})]

      {output, status} ->
        child_steps(output) ||
          [Map.merge(handed, %{result: "failed", exit: status, output: output})]
    end
  end

  defp child_steps(output) do
    with [line | _earlier] <-
           output
           |> String.split("\n")
           |> Enum.reverse()
           |> Enum.filter(&String.starts_with?(&1, ~s({"steps"))),
         {:ok, %{"steps" => steps}} <- JSON.decode(line) do
      for step <- steps, do: Map.new(step, fn {key, value} -> {known(key), value} end)
    else
      _other -> nil
    end
  end

  # ⚠️ A key the child's report adds that this task does not know stays a string.
  defp known(key) do
    String.to_existing_atom(key)
  rescue
    ArgumentError -> key
  end

  defp follow_lock(ref) do
    with {:ok, source} <- git(["show", "#{ref}:mix.lock"]) do
      path =
        Path.join(
          System.tmp_dir!(),
          "lagrange-lock-#{System.pid()}-#{:rand.uniform(1_000_000_000)}"
        )

      File.write!(path, source)
      framework = Mix.Dep.Lock.read(path)
      File.rm(path)
      lock = Mix.Dep.Lock.read(at("mix.lock"))

      # platform/FR-105/S8: an undeclared hex entry the product holds above the new ref's stays.
      undeclared =
        framework
        |> Map.drop(RestatedDeps.product_deps(root()))
        |> Map.take(Map.keys(lock))
        |> Map.reject(fn {dep, theirs} -> ahead?(lock[dep], theirs) end)

      Mix.Dep.Lock.write(
        lock |> Map.merge(undeclared) |> Map.merge(newer(lock, framework, root())),
        file: at("mix.lock")
      )
    end
  end

  # The hex entries of `source` above `lock`'s that the requirement under
  # `root` allows (`platform/FR-108`).
  defp newer(lock, source, root) do
    requirements = RestatedDeps.requirements(root)

    for {dep, theirs} <- source,
        {:ok, ours} <- [Map.fetch(lock, dep)],
        hex?(theirs) and hex?(ours),
        Version.compare(elem(theirs, 2), elem(ours, 2)) == :gt,
        allows?(requirements[dep], elem(theirs, 2)),
        into: %{},
        do: {dep, theirs}
  end

  defp hex?(entry), do: is_tuple(entry) and elem(entry, 0) == :hex

  defp ahead?(ours, theirs),
    do: hex?(ours) and hex?(theirs) and Version.compare(elem(ours, 2), elem(theirs, 2)) == :gt

  defp allows?(nil, _version), do: true
  defp allows?(requirement, version), do: Version.match?(version, requirement)

  defp prebuilt(quiet?) do
    if File.dir?(at(@prebuilt)) do
      lock = Path.join(at(@prebuilt), "mix.lock")
      prebuilt = Mix.Dep.Lock.read(lock)
      carried = newer(prebuilt, Mix.Dep.Lock.read(at("mix.lock")), at(@prebuilt))
      Mix.Dep.Lock.write(Map.merge(prebuilt, carried), file: lock)
      [step("lagrange_gen.prewarm.lock", ["lagrange_gen.prewarm.lock", "--write"], quiet?)]
    else
      []
    end
  end

  defp restore(mix_exs, lock, saved, old, new, quiet?, env) do
    report = restore_tree(saved, new)
    File.write!(at("mix.exs"), mix_exs)

    case lock do
      {:ok, text} -> File.write!(at("mix.lock"), text)
      {:error, _absent} -> File.rm(at("mix.lock"))
    end

    "restore"
    |> step(["deps.get"], quiet?, env)
    |> Map.merge(%{from: new, to: old})
    |> Map.update(:output, report, &(report <> "\n" <> &1))
  end

  # platform/FR-349: the product's files as the run found them, as a tree object written
  # through a temporary index, so the product's own index is never touched.
  defp snapshot do
    case write_tree() do
      {:ok, tree} -> tree
      :error -> nil
    end
  end

  defp write_tree do
    index = temporary_index()

    with {:ok, _added} <- tree_git(["add", "-A", "--", "."], index),
         {:ok, tree} <- tree_git(["write-tree"], index) do
      File.rm(index)
      {:ok, String.trim(tree)}
    end
  end

  defp restore_tree(nil, _new) do
    "No git tree to restore from: only mix.exs and mix.lock are back as they were."
  end

  defp restore_tree(saved, new) do
    ref = "refs/lagrange/upgrade/" <> String.slice(new, 0, 8)

    with {:ok, current} <- write_tree(),
         {:ok, before} <- tree_git(["commit-tree", saved, "-m", "tree before the upgrade"]),
         {:ok, kept} <-
           tree_git([
             "commit-tree",
             current,
             "-p",
             String.trim(before),
             "-m",
             "tree the upgrade wrote"
           ]),
         {:ok, _ref} <- tree_git(["update-ref", ref, String.trim(kept)]),
         {:ok, diff} <-
           tree_git(["diff", "--name-status", "-z", "--no-renames", "--relative", saved, current]) do
      {added, changed} =
        diff
        |> String.split("\0", trim: true)
        |> Enum.chunk_every(2)
        |> Enum.split_with(&(hd(&1) == "A"))

      put_back(saved, Enum.map(changed, &List.last/1))
      Enum.each(added, &File.rm(at(List.last(&1))))

      lines =
        Enum.map(changed, &("restored " <> List.last(&1))) ++
          Enum.map(added, &("removed " <> List.last(&1)))

      Enum.join(lines ++ ["The upgrade's tree is kept: git checkout #{ref} -- ."], "\n")
    else
      _failed ->
        "The tree could not be restored: only mix.exs and mix.lock are back as they were."
    end
  end

  defp put_back(_saved, []), do: :ok

  defp put_back(saved, paths) do
    index = temporary_index()
    {:ok, _read} = tree_git(["read-tree", saved], index)
    {:ok, _written} = tree_git(["checkout-index", "-f", "--" | paths], index)
    File.rm(index)
  end

  defp temporary_index,
    do:
      Path.join(
        System.tmp_dir!(),
        "lagrange_upgrade-#{System.pid()}-#{:rand.uniform(1_000_000_000)}.index"
      )

  defp tree_git(args, index \\ nil) do
    identity = [
      {"GIT_AUTHOR_NAME", "lagrange.upgrade"},
      {"GIT_AUTHOR_EMAIL", "lagrange@localhost"},
      {"GIT_COMMITTER_NAME", "lagrange.upgrade"},
      {"GIT_COMMITTER_EMAIL", "lagrange@localhost"}
    ]

    env = if index, do: [{"GIT_INDEX_FILE", index} | identity], else: identity

    case System.cmd(executable("git"), args, cd: root(), env: env, stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      {_out, _status} -> :error
    end
  end

  defp finish(steps, from, new, quiet?) do
    playbook =
      for task <- playbook(), do: step(task, [task], quiet?)

    skills =
      for name <- skills(),
          do: step(name, [name, "--yes"], quiet?, @skills_env)

    copies =
      for agents <- copies(),
          do: step(@copies, [@copies, "--agents", agents], quiet?, @skills_env)

    prebuilt = prebuilt(quiet?)
    mise = mise_toml(new)
    precommit = main_red(step("precommit", ["precommit"], quiet?))
    message = message(from, new)
    File.mkdir_p!(Path.dirname(at(@message)))
    File.write!(at(@message), message)

    steps ++
      points(from, new, "ok") ++
      playbook ++
      skills ++
      copies ++
      prebuilt ++
      mise ++
      [precommit, %{step: "message", path: @message, result: "ok", message: message}]
  end

  # coding-loop/FR-10187: a precommit red only in files the run left as it found them is
  # main's, so it neither fails the upgrade nor restores the old pin; the rule is the
  # landing's (`Gatehouse.Landing.refusing/2`, coding-loop/FR-10396).
  defp main_red(%{result: "failed"} = precommit) do
    {status, _} =
      System.cmd("git", ["status", "--porcelain", "--untracked-files=all"], cd: root())

    touched = for line <- String.split(status, "\n", trim: true), do: String.slice(line, 3..-1//1)

    found =
      with {:ok, text} <- File.read(at(".gatehouse/reds.jsonl")) do
        for line <- String.split(text, "\n", trim: true), r = JSON.decode!(line) do
          %{step: r["step"], file: r["file"], line: r["line"], message: r["failure"] || ""}
        end
      end

    # Gatehouse is an optional dependency of this package (platform/FR-067).
    if is_list(found) and found != [] and Code.ensure_loaded?(Gatehouse.Landing) and
         Gatehouse.Landing.refusing(found, touched: touched) == [],
       do:
         Map.merge(precommit, %{result: "red_main", files: Enum.uniq(Enum.map(found, & &1.file))}),
       else: precommit
  end

  defp main_red(precommit), do: precommit

  defp plan(old, from, new) do
    links(false) ++
      [
        %{
          step: "pin",
          from: old,
          to: new,
          result: "planned",
          diff: ~s|- ref: "#{old}"\n+ ref: "#{new}"|
        }
      ] ++
      impact(from, new) ++
      points(from, new, "planned") ++
      for(package <- upgraders(new), do: %{step: "#{package}.upgrade", result: "planned"}) ++
      for(
        task <- playbook() ++ skills() ++ Enum.map(copies(), fn _ -> @copies end),
        do: %{step: task, result: "planned"}
      ) ++
      [%{step: "message", path: @message, result: "planned", message: message(from, new)}]
  end

  defp impact(from, new) do
    packages = Enum.uniq(packages(from) ++ packages(new))

    dropped =
      for package <- packages, row <- snapshot(from, package) -- snapshot(new, package), do: row

    upgraders =
      for package <- packages,
          {:ok, source} <- [
            git(["show", "#{new}:packages/#{package}/lib/mix/tasks/#{package}.upgrade.ex"])
          ],
          do: source

    case impact_rows(dropped, upgraders) do
      [] ->
        []

      rows ->
        [
          %{
            step: "impact",
            result: "planned",
            rows: rows,
            output: Enum.map_join(rows, "\n", &describe/1)
          }
        ]
    end
  end

  @extension "packages/lagrange_resource/lib/lagrange/extension.ex"
  @extension_changelog "packages/lagrange_resource/CHANGELOG.md"
  @point_label ~r/([A-Z][\w.]*)\.([a-z_][\w?!]*)\/\d+/

  defp points(from, new, result) do
    if contract_major(new) > contract_major(from) do
      entries = breaking(new) -- breaking(from)

      case Enum.filter(entries, &contributed?/1) do
        [] -> []
        found -> [%{step: "points", result: result, output: Enum.join(found, "\n")}]
      end
    else
      []
    end
  end

  defp contract_major(ref) do
    with {:ok, text} <- git(["show", "#{ref}:#{@extension}"]),
         [_, major] <- Regex.run(~r/@contract_version "(\d+)\.\d+"/, text) do
      String.to_integer(major)
    else
      _ -> 0
    end
  end

  defp breaking(ref) do
    case git(["show", "#{ref}:#{@extension_changelog}"]) do
      {:ok, text} ->
        for section <- text |> String.split(~r/^### Breaking\s*$/m) |> tl(),
            entry <- section |> String.split(~r/^#/m, parts: 2) |> hd() |> String.split(~r/^- /m),
            String.contains?(entry, "Affects:"),
            do: "- " <> String.trim(entry)

      :error ->
        []
    end
  end

  defp contributed?(entry) do
    sources =
      for dir <- ["lib", Path.join(["apps", "*", "lib"])],
          path <- Path.wildcard(at(dir <> "/**/*.ex")),
          do: File.read!(path)

    Enum.any?(Regex.scan(@point_label, entry), fn [_, module, fun] ->
      Enum.any?(
        sources,
        &(Regex.match?(~r/@behaviour\s+#{Regex.escape(module)}\b(?!\.)/, &1) and
            Regex.match?(~r/\bdef #{Regex.escape(fun)}\b/, &1))
      )
    end)
  end

  # ⚠️ The loaded project's apps are the product's only when the root is that project.
  defp impact_rows(dropped, upgraders) do
    apps =
      if root() == File.cwd!(),
        do: Enum.map(Map.values(Mix.Project.apps_paths() || %{}), &at/1),
        else: []

    for row <- UpgradeImpact.rows(dropped, upgraders, [root() | apps]),
        do:
          Map.update!(row, :files, fn files ->
            Enum.map(files, &Path.relative_to(Path.expand(&1), root()))
          end)
  end

  defp snapshot(ref, package) do
    case git(["show", "#{ref}:packages/#{package}/api.snapshot"]) do
      {:ok, text} ->
        for row <- String.split(text, "\n"), row != "", not String.starts_with?(row, "#"), do: row

      :error ->
        []
    end
  end

  defp describe(%{row: row, files: files, covered: covered}) do
    "`#{row}` in #{Enum.join(files, ", ")}: " <>
      if(covered, do: "an upgrader covers it", else: "no upgrader covers it")
  end

  defp restated(new) do
    case RestatedDeps.restatements(root(), framework(new)) do
      [] ->
        %{step: "restated deps", result: "ok"}

      found ->
        %{
          step: "restated deps",
          result: if(Enum.any?(found, &RestatedDeps.blocking?/1), do: "failed", else: "reported"),
          output: Enum.map_join(found, "\n", &RestatedDeps.describe/1)
        }
    end
  end

  defp playbook do
    generated? =
      Enum.any?(Path.wildcard(at("ops/**/site.yml")), fn path ->
        path |> File.read!() |> String.starts_with?(@generated)
      end)

    if generated?, do: ["lagrange.host.playbook"], else: []
  end

  defp mise_toml(ref) do
    with {:ok, product} <- File.read(at("mise.toml")),
         {:ok, framework} <- git(["show", "#{ref}:mise.toml"]) do
      File.write!(at("mise.toml"), LagrangeGen.MiseToml.merge(product, framework))
      [%{step: "mise.toml", result: "ok"}]
    else
      _none -> []
    end
  end

  defp skills do
    if File.read!(at("mix.exs")) =~ @skills_config, do: ["usage_rules.sync"], else: []
  end

  # platform/FR-381: the agents whose folders the product's record of skill copies names.
  defp copies do
    with {:ok, text} <- File.read(at(".gatehouse/skills.json")),
         [_ | _] = files <- text |> JSON.decode!() |> Map.get("files", %{}) |> Map.keys() do
      agents = for "." <> file <- files, do: file |> String.split("/") |> hd()
      [agents |> Enum.uniq() |> Enum.sort() |> Enum.join(",")]
    else
      _none -> []
    end
  end

  defp step(name, args, quiet?, env \\ []) do
    command = Enum.join(["mix" | args], " ")
    fetching? = name in @fetching
    env = if fetching?, do: @git_env ++ env, else: env
    limit = if fetching?, do: Process.get(:step_timeout, @step_timeout), else: 0

    # A fetching step sees no LAGRANGE_PATH, so a pin through lagrange_source/1 is the
    # git pin mix.lock records; the redirect still fetches it from the checkout
    # (platform/FR-271).
    inherited =
      if fetching?,
        do: List.keyreplace(child_env(), "LAGRANGE_PATH", 0, {"LAGRANGE_PATH", nil}),
        else: child_env()

    case shell(command, quiet?, inherited ++ env, limit) do
      {_output, 0} ->
        %{step: name, result: "ok"}

      {:timeout, seconds} ->
        %{
          step: name,
          result: "failed",
          exit: 124,
          output:
            "#{name} timed out after #{seconds} s and was ended with everything it started. " <>
              "A fetching step hangs on git or network; check the connection and the remote, " <>
              "then run this task again (--step-timeout SECONDS changes the deadline, 0 removes it)."
        }

      {nil, status} ->
        %{step: name, result: "failed", exit: status}

      {output, status} ->
        %{step: name, result: "failed", exit: status, output: output}
    end
  end

  defp shell(command, quiet?, env, limit) do
    pidfile =
      Path.join(
        System.tmp_dir!(),
        "lagrange_step-#{System.pid()}-#{:rand.uniform(1_000_000_000)}.pid"
      )

    port =
      Port.open({:spawn_executable, executable("sh")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        cd: root(),
        args: ["-c", "echo $$ > #{pidfile}; exec #{command}"],
        env:
          for(
            {k, v} <- env,
            do: {String.to_charlist(k), if(v, do: String.to_charlist(v), else: false)}
          )
      ])

    deadline =
      if limit > 0, do: System.monotonic_time(:millisecond) + limit * 1000, else: :infinity

    result = collect(port, quiet?, deadline, [])

    result =
      case result do
        :timeout ->
          kill_tree(pidfile)
          {:timeout, limit}

        {output, status} ->
          {if(quiet?, do: String.replace_invalid(output), else: nil), status}
      end

    File.rm(pidfile)
    result
  end

  defp collect(port, quiet?, deadline, acc) do
    wait =
      if deadline == :infinity,
        do: :infinity,
        else: max(deadline - System.monotonic_time(:millisecond), 0)

    receive do
      {^port, {:data, data}} ->
        unless quiet?, do: print(data)
        collect(port, quiet?, deadline, [acc | data])

      {^port, {:exit_status, status}} ->
        {IO.iodata_to_binary(acc), status}
    after
      wait ->
        :timeout
    end
  end

  defp print(data) do
    if mix_shell() == Mix.Shell.IO, do: IO.binwrite(data), else: mix_shell().info(data)
  end

  defp kill_tree(pidfile) do
    with {:ok, text} <- File.read(pidfile),
         {pid, ""} when pid > 1 <- Integer.parse(String.trim(text)) do
      pids = descendants(pid)

      System.cmd(executable("kill"), ["-KILL" | Enum.map([pid | pids], &Integer.to_string/1)],
        stderr_to_stdout: true
      )
    end
  end

  defp descendants(pid) do
    case System.cmd(executable("pgrep"), ["-P", Integer.to_string(pid)], stderr_to_stdout: true) do
      {out, 0} ->
        children = out |> String.split("\n", trim: true) |> Enum.map(&String.to_integer/1)
        children ++ Enum.flat_map(children, &descendants/1)

      _none ->
        []
    end
  end

  defp from_checkout(mix_exs) do
    if url = pin_url(mix_exs), do: redirect(url), else: []
  end

  defp pin_url(mix_exs) do
    case Regex.run(@url, mix_exs) do
      [_pin, "git", url] -> url
      [_pin, "github", repo] -> "https://github.com/#{repo}.git"
      nil -> nil
    end
  end

  # platform/FR-272: the ref must be a branch or tag tip of the pin's own URL, or an
  # ancestor of one, read without the redirect, so every other clone can fetch it.
  defp pushed!(mix_exs, ref) do
    with url when is_binary(url) <- pin_url(mix_exs) do
      {:ok, sha} = git(["rev-parse", "#{ref}^{commit}"])
      sha = String.trim(sha)
      tips = tips!(url, ref)

      unless sha in tips or Enum.any?(tips, &ancestor?(sha, &1)) or fetched?(url, tips, sha),
        do: Mix.raise(unpushed(url, ref, sha))
    end
  end

  defp tips!(url, ref) do
    case System.cmd(executable("git"), ["ls-remote", "--heads", "--tags", url],
           env: [{"GIT_CONFIG_COUNT", nil} | @git_env],
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        for [sha] <- Regex.scan(~r/^[0-9a-f]{40}(?=\t)/m, out), uniq: true, do: sha

      {out, _status} ->
        Mix.raise(
          "Could not read #{url}, the pin's git: URL, to check that #{ref} is pushed there:\n" <>
            String.trim(out) <> "\nFix the URL or the access to it, then run this task again."
        )
    end
  end

  defp ancestor?(sha, tip), do: match?({:ok, _}, git(["merge-base", "--is-ancestor", sha, tip]))

  defp fetched?(url, tips, sha) do
    case Enum.reject(tips, &commit?/1) do
      [] ->
        false

      missing ->
        match?({:ok, _}, git(["fetch", "--quiet", url | missing])) and
          Enum.any?(missing, &ancestor?(sha, &1))
    end
  end

  defp unpushed(url, ref, sha) do
    branch =
      case git(["for-each-ref", "--contains", sha, "--format=%(refname:short)", "refs/heads"]) do
        {:ok, <<_, _::binary>> = out} -> out |> String.split("\n", trim: true) |> hd()
        _none -> "#{sha}:refs/heads/<branch>"
      end

    "#{ref} (#{sha}) is on no branch or tag of #{url}, the pin's git: URL, so no other " <>
      "clone of the product could fetch it. Push it first: `git -C #{checkout()} push #{url} #{branch}`, " <>
      "then run this task again."
  end

  defp redirect(url) do
    [
      {"GIT_CONFIG_COUNT", "2"},
      {"GIT_CONFIG_KEY_0", "url.#{Path.expand(checkout(), root())}.insteadOf"},
      {"GIT_CONFIG_VALUE_0", url},
      {"GIT_CONFIG_KEY_1", "uploadpack.allowAnySHA1InWant"},
      {"GIT_CONFIG_VALUE_1", "true"}
    ]
  end

  defp child_env, do: for(name <- @child_env, do: {name, LagrangeApp.Env.get(name)})

  defp root, do: Process.get({__MODULE__, :root}) || File.cwd!()
  defp at(path), do: Path.join(root(), path)
  defp mix_shell, do: Process.get({__MODULE__, :shell}) || Mix.shell()

  defp executable(name) do
    path = LagrangeApp.Env.get("PATH", "")

    case :os.find_executable(String.to_charlist(name), String.to_charlist(path)) do
      false -> Mix.raise("#{name} is not on PATH (#{path})")
      found -> List.to_string(found)
    end
  end

  defp report(steps, true), do: mix_shell().info(JSON.encode!(%{steps: steps}))

  defp report(steps, _text) do
    for step <- steps do
      if step[:diff], do: mix_shell().info("mix.exs\n" <> step.diff)
      if step[:output], do: mix_shell().info(step.output)

      mix_shell().info(
        "#{step.step}: #{step.result}" <> if(step[:exit], do: " (exit #{step.exit})", else: "")
      )
    end

    case List.last(steps) do
      %{message: message, path: path} ->
        mix_shell().info("\nCommit message (#{path}):\n\n" <> message)

      %{step: "restated deps"} ->
        mix_shell().info("\nmix.exs is unchanged; delete those lines and run this task again.")

      %{step: "restore", to: old} ->
        mix_shell().info(
          "\nmix.exs is back at #{old}; fix the failed step and run this task again."
        )

      _handed_off ->
        :ok
    end
  end

  defp upgraders(ref) do
    for package <- packages(ref),
        {:ok, source} <- [
          git(["show", "#{ref}:packages/#{package}/lib/mix/tasks/#{package}.upgrade.ex"])
        ],
        not String.contains?(source, "Igniter.Upgrades"),
        do: package
  end

  defp packages(ref), do: ref |> framework() |> Map.keys() |> Enum.sort()

  defp framework(ref), do: RestatedDeps.framework(root(), RestatedDeps.at_ref(checkout(), ref))

  defp message(old, new) do
    paths = Enum.map(packages(new), &"packages/#{&1}")
    {:ok, log} = git(["log", "--oneline", "#{old}..#{new}", "--" | paths])

    changes =
      for path <- paths,
          {:ok, diff} = git(["diff", old, new, "--", path <> "/CHANGELOG.md"]),
          lines =
            for(
              "+" <> line <- String.split(diff, "\n"),
              not String.starts_with?(line, "++"),
              do: line
            ),
          Enum.any?(lines, &(String.trim(&1) != "")),
          do: "#{Path.basename(path)}:\n" <> Enum.join(lines, "\n")

    body =
      ["#{old}..#{new}:\n" <> String.trim_trailing(log) | changes]
      |> Enum.join("\n\n")
      |> String.split("\n")
      |> Enum.map_join("\n", &wrap/1)

    "Move the Lagrange pin to #{new}\n\n" <> body <> "\n"
  end

  defp wrap(line) do
    if String.length(String.trim_trailing(line)) <= @width do
      line
    else
      [marker, space] = Regex.run(~r/^(\s*)(?:- )?/, line)
      indent = space <> "  "
      rest = String.replace_prefix(line, marker, "")

      [first | words] =
        for span <- ~r/(?:`[^`]*`|\S)+/ |> Regex.scan(rest) |> List.flatten(),
            word <-
              if(String.length(indent <> span) > @width, do: String.split(span), else: [span]),
            do: word

      {done, last} =
        Enum.reduce(words, {[], marker <> first}, fn word, {done, current} ->
          if String.length(current <> " " <> word) <= @width,
            do: {done, current <> " " <> word},
            else: {[current | done], indent <> word}
        end)

      Enum.join(Enum.reverse([last | done]), "\n")
    end
  end

  defp checkout, do: LagrangeApp.Env.get("LAGRANGE_PATH") || at("deps/lagrange")

  defp fetchable?(ref) do
    Path.expand(checkout(), root()) == Path.expand(at("deps/lagrange")) or
      match?({:ok, <<_, _::binary>>}, git(["for-each-ref", "--contains", ref, "refs/heads"]))
  end

  defp commit?(ref), do: match?({:ok, _}, git(["cat-file", "-e", "#{ref}^{commit}"]))

  defp git(args) do
    case System.cmd(executable("git"), ["-C", checkout() | args], stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      {_out, _status} -> :error
    end
  end
end
