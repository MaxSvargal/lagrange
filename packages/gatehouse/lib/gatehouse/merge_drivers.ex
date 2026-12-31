defmodule Gatehouse.MergeDrivers do
  @moduledoc """
  The `tasks` and `regenerate` merge drivers of the hot bookkeeping files
  (`coding-loop/FR-358`).

  `tasks` merges a `tasks.md` with `git merge-file --diff3` and resolves a
  conflict only where each task differs between the sides in its checkbox
  alone: a task one side ticked (adding notes under it, such as its
  `Fault-injection:` and `Caught-by:` lines) and the other left as the base
  had it keeps the ticked side. A task changed in any other way, or on both
  sides, leaves the whole conflict marked.

  `regenerate` keeps the base side so the merge goes on, and merges what no writer
  writes (`Gatehouse.MergeDrivers.Generated`);
  a landing puts the base's copy back before it judges the branch (`put_back/3`,
  `landing/FR-017`), and `regenerate/3` rewrites each such file from its writer on
  the merged tree and commits it in the merge. The writer of a package snapshot and of a file with
  a generated Ash region is built in; any other is the mix task `merge_writers:` in `.gatehouse.exs` names for the
  file's glob (`coding-loop/FR-2691`).

  `po` merges a gettext catalog by entry (`Gatehouse.MergeDrivers.Po`,
  `coding-loop/FR-2690`).
  """
  @moduledoc tier: :public

  alias Gatehouse.MergeDrivers.Generated
  alias Gatehouse.PackageSurface.Api

  @box ~r/\A(?<head>\s*- \[)(?<box>[ xX~])(?<tail>\].*)\z/s
  @writers %{"api.snapshot" => :api, "test_kit.snapshot" => :test_kit}
  @ash_marker "<!-- ash-derived:start"
  @ash_writer ["gatehouse.openspec.ash_sync"]
  # The landing's own steps judge what it derives, so the commit hook runs no gate over the branch.
  @derived [{"GATEHOUSE_IN_HOOK", "1"}]
  @unset ["MIX_ENV", "MIX_DEPS_PATH", "MIX_BUILD_PATH", "MIX_BUILD_ROOT", "MIX_LOCKFILE"]

  @doc """
  The git config of each driver, for a checkout whose `tasks` script is
  `script`; the `regenerate`, `record` (`Gatehouse.MergeDrivers.Record`,
  `coding-loop/FR-961`), `po` and `bookkeeping` (`verification/FR-050`)
  scripts are its siblings.
  """
  @spec config(Path.t()) :: [{String.t(), String.t()}]
  def config(script) do
    record = Path.join(Path.dirname(script), "record_merge.exs")
    po = Path.join(Path.dirname(script), "po_merge.exs")
    regenerate = Path.join(Path.dirname(script), "regenerate_merge.exs")
    bookkeeping = Path.join(Path.dirname(script), "bookkeeping_merge.exs")

    [
      {"merge.tasks.name", "tasks.md checkboxes, the ticked side"},
      {"merge.tasks.driver", "elixir #{script} %O %A %B %P %L"},
      {"merge.regenerate.name", "generated files, rewritten by their writer after the merge"},
      {"merge.regenerate.driver", "elixir #{regenerate} %O %A %B"},
      {"merge.record.name", "generated records, the side that names the merged tree"},
      {"merge.record.driver", "elixir #{record} %O %A %B %P"},
      {"merge.po.name", "gettext catalogs, by msgctxt and msgid"},
      {"merge.po.driver", "elixir #{po} %O %A %B %P %L"},
      {"merge.bookkeeping.name", "Bookkeeping rows"},
      {"merge.bookkeeping.driver", "elixir #{bookkeeping} %O %A %B %P %L"}
    ]
  end

  @doc "Registers the drivers in the checkout at `root`, writing only the keys that differ."
  @spec register(Path.t(), Path.t()) :: :ok
  def register(root, script), do: set(root, config(script))

  @doc """
  `:ok` when the clone at `root` runs each driver of `config/1` with the command
  `script`'s checkout gives it, else the names of the drivers it lacks or runs
  otherwise (`coding-loop/FR-1574`).
  """
  @spec check(Path.t(), Path.t()) :: :ok | {:error, [String.t()]}
  def check(root, script) do
    wrong =
      for {key, value} <- config(script),
          ["merge", name, "driver"] <- [String.split(key, ".")],
          git(root, ["config", "--get", key]) != {value <> "\n", 0},
          do: name

    if wrong == [], do: :ok, else: {:error, wrong}
  end

  @doc false
  @spec set(Path.t(), [{String.t(), String.t()}]) :: :ok
  def set(root, pairs) do
    for {key, value} <- pairs,
        System.cmd("git", ["config", "--get", key], cd: root, stderr_to_stdout: true) !=
          {value <> "\n", 0},
        do: write(root, key, value, 10)

    :ok
  end

  defp write(root, key, value, tries) do
    case System.cmd("git", ["config", key, value], cd: root, stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      {out, _} ->
        if tries > 1 and out =~ "could not lock config file" do
          Process.sleep(:rand.uniform(100) + 50)
          write(root, key, value, tries - 1)
        else
          raise "git config #{key}: #{String.trim(out)}"
        end
    end
  end

  @doc """
  The `tasks` merge of three texts: `{:ok, text}`, or `{:conflict, text}`
  with every conflict it could not resolve left marked.
  """
  @spec tasks(String.t(), String.t(), String.t(), pos_integer()) ::
          {:ok, String.t()} | {:conflict, String.t()}
  def tasks(base, ours, theirs, marker \\ 7), do: merge_file(base, ours, theirs, marker, &pick/1)

  # `git merge-file --diff3` of three texts, each conflict hunk handed to `pick` as its
  # `[base, ours, theirs]` lines: `{:ok, lines}` replaces the hunk, `:conflict` leaves it marked.
  @doc false
  def merge_file(base, ours, theirs, marker, pick) do
    Gatehouse.TempPath.with_path("tasks-merge", fn dir ->
      File.mkdir_p!(dir)

      files =
        for {name, text} <- [ours: ours, base: base, theirs: theirs], do: write(dir, name, text)

      labels = ["-L", "ours", "-L", "base", "-L", "theirs"]
      args = ["merge-file", "-p", "--diff3", "--marker-size=#{marker}" | labels] ++ files

      case System.cmd("git", args) do
        {text, 0} -> {:ok, text}
        {text, status} when status in 1..127 -> resolve(text, marker, pick)
        {_, status} -> raise "git merge-file exited #{status}"
      end
    end)
  end

  @doc "Runs the `tasks` driver on git's `%O %A %B %P %L` and returns its exit status."
  @spec main([String.t()]) :: 0 | 1
  def main([base, ours, theirs, _path | rest]) do
    marker = with [size | _] <- rest, {n, ""} <- Integer.parse(size), do: n, else: (_ -> 7)

    {status, text} =
      case tasks(File.read!(base), File.read!(ours), File.read!(theirs), marker) do
        {:ok, text} -> {0, text}
        {:conflict, text} -> {1, text}
      end

    File.write!(ours, text)
    status
  end

  @doc """
  Rewrites from its writer each file of `dir` with `merge=regenerate` that
  a commit since `before` changed, and commits the result into `HEAD` when it is a
  merge (else as a commit of its own). A `merge_writers:` task runs once in
  `dir` for all its files, with `env`. Fails naming a file with no writer or
  a writer that failed, or with `:lost` a writer that had no room or was stopped
  (`landing/FR-014`).
  """
  @spec regenerate(Path.t(), String.t(), [{String.t(), String.t()}]) ::
          :ok | {:error | :lost, String.t()}
  def regenerate(dir, before, env \\ []) do
    with {:ok, paths} <- generated(dir, before),
         {built_in, rest} = Enum.split_with(paths, &Map.has_key?(@writers, Path.basename(&1))),
         {sections, rest} = Enum.split_with(rest, &ash_section?(dir, &1)),
         :ok <- write_all(dir, built_in),
         :ok <- write_sections(dir, sections, env),
         :ok <- run_writers(dir, rest, env) do
      commit(dir, paths, env)
    end
  end

  @doc """
  Puts each `merge=regenerate` file that a commit since `before` changed back as
  `before` holds it, committed as `regenerate/3` commits, so nobody judges or lands
  what a branch wrote in it (`landing/FR-017`). A file with a generated Ash region
  whose text outside the region differs from `before`'s stays as it is.
  """
  @spec put_back(Path.t(), String.t(), [{String.t(), String.t() | nil}]) ::
          :ok | {:error, String.t()}
  def put_back(dir, before, env) do
    {:ok, paths} = generated(dir, before)

    back =
      for path <- paths,
          {held, 0} <- [git(dir, ["show", "#{before}:#{path}"], env)],
          Generated.frame(held) == Generated.frame(File.read!(Path.join(dir, path))) do
        File.write!(Path.join(dir, path), held)
        path
      end

    commit(dir, back, env)
  end

  @ash_subject "specs: regenerate Ash sections"
  @snapshots ["*.snapshot"]
  @snapshot_subject "api: regenerate package snapshots"

  @doc """
  Runs `mix gatehouse.openspec.ash_sync` in `dir` when a tracked Markdown
  file holds a generated Ash region, and commits the Markdown it rewrote as
  one derived commit, `#{@ash_subject}` (`gates/FR-2000`). Then, when the
  tree tracks an `api.snapshot`, runs `mix gatehouse.api --write` and commits
  what it rewrote as `#{@snapshot_subject}`, so a snapshot never lags the
  source a landing merged. `:ok`, or the writer's or the commit's failure, as in `regenerate/3`.
  """
  @spec ash_sections(Path.t(), [{String.t(), String.t()}]) :: :ok | {:error | :lost, String.t()}
  def ash_sections(dir, env \\ []) do
    with :ok <-
           derived(dir, env, @ash_writer, ["*.md"], @ash_subject, fn ->
             match?({_, 0}, git(dir, ["grep", "-q", "-F", @ash_marker, "--", "*.md"], env))
           end) do
      derived(dir, env, ["gatehouse.api", "--write"], @snapshots, @snapshot_subject, fn ->
        match?({<<_, _::binary>>, 0}, git(dir, ["ls-files", "--" | @snapshots], env))
      end)
    end
  end

  defp derived(dir, env, task, pathspec, subject, wanted?) do
    with true <- wanted?.(),
         {:cont, :ok} <- mix_writer(dir, task, env),
         {_, 0} <- git(dir, ["add", "-u", "--" | pathspec], env),
         {_, 1} <- git(dir, ["diff", "--cached", "--quiet"], env) do
      args = ["commit", "-q", "-m", subject | run_trailer(env)]

      case git(dir, args, env ++ [{"GATEHOUSE_ACTOR", "runner"} | @derived]) do
        {_, 0} -> :ok
        {out, _} -> {:error, "committing `#{subject}` failed in #{dir}:\n" <> out}
      end
    else
      {:halt, error} -> error
      _nothing_to_regenerate -> :ok
    end
  end

  defp run_trailer(env),
    do:
      for({"GATEHOUSE_LOOP_RUN", run} <- env, arg <- ["--trailer", "Loop-Run: " <> run], do: arg)

  # A file with an Ash region has a built-in writer, the task `ash_sections/2` runs.
  defp ash_section?(dir, path), do: File.read!(Path.join(dir, path)) =~ @ash_marker

  defp write_sections(_dir, [], _env), do: :ok

  defp write_sections(dir, _paths, env) do
    with {:cont, :ok} <- mix_writer(dir, @ash_writer, env),
         do: :ok,
         else: ({:halt, error} -> error)
  end

  defp run_writers(_dir, [], _env), do: :ok

  defp run_writers(dir, paths, env) do
    writers = Gatehouse.Config.get(:merge_writers, [], dir)

    owned =
      Enum.map(paths, fn path ->
        {path, Enum.find(writers, fn {glob, _args} -> Gatehouse.Glob.match?(glob, path) end)}
      end)

    case for({path, nil} <- owned, do: path) do
      [] ->
        owned
        |> Enum.map(fn {_path, {_glob, args}} -> args end)
        |> Enum.uniq()
        |> Enum.reduce_while(:ok, fn args, :ok -> mix_writer(dir, args, env) end)

      [path | _] ->
        {:error,
         "#{path} is declared merge=regenerate and has no writer; " <>
           "name its mix task under merge_writers: in .gatehouse.exs"}
    end
  end

  defp mix_writer(dir, args, env) do
    env = Enum.map(@unset, &{&1, nil}) ++ env

    case System.cmd(Gatehouse.Config.override(:mix) || "mix", args,
           cd: dir,
           env: env,
           stderr_to_stdout: true
         ) do
      {_, 0} ->
        {:cont, :ok}

      {out, status} ->
        {:halt,
         {if(Gatehouse.StaticCheck.lost?(status), do: :lost, else: :error),
          "the writer `mix #{Enum.join(args, " ")}` exited #{status} in #{dir}:\n" <>
            String.trim(out)}}
    end
  end

  defp generated(dir, before) do
    # The driver keeps the base side, so a file two branches changed equals `before`
    # after the merge: the commits name it, the diff does not.
    {diff, 0} = git(dir, ["diff", "--name-only", before, "HEAD"])
    {log, 0} = git(dir, ["log", "--name-only", "--format=", before <> "..HEAD"])

    (diff <> log)
    |> String.split("\n", trim: true)
    |> Enum.uniq()
    |> Enum.filter(&File.regular?(Path.join(dir, &1)))
    |> case do
      [] ->
        {:ok, []}

      paths ->
        {attrs, 0} = git(dir, ["check-attr", "merge", "--" | paths])

        generated =
          for line <- String.split(attrs, "\n", trim: true),
              [path, "merge", "regenerate"] <- [String.split(line, ": ")],
              do: path

        {:ok, generated}
    end
  end

  defp write_all(dir, paths) do
    Enum.reduce_while(paths, :ok, fn path, :ok ->
      try do
        package = Path.join(dir, Path.dirname(path))
        File.write!(Path.join(dir, path), Api.render(package, @writers[Path.basename(path)]))
        {:cont, :ok}
      rescue
        error ->
          {:halt, {:error, "the writer of #{path} failed: #{Exception.message(error)}"}}
      end
    end)
  end

  defp commit(_dir, [], _env), do: :ok

  defp commit(dir, paths, env) do
    {_, 0} = git(dir, ["add", "--" | paths], env)

    case git(dir, ["diff", "--cached", "--quiet"], env) do
      {_, 0} ->
        :ok

      _changed ->
        {parents, 0} = git(dir, ["rev-list", "--parents", "-n", "1", "HEAD"], env)

        args =
          if length(String.split(parents)) > 2,
            do: ["commit", "-q", "--amend", "--no-edit"],
            else: [
              "commit",
              "-q",
              "-m",
              "Regenerate #{Enum.join(paths, ", ")}" | run_trailer(env)
            ]

        case git(dir, args, env ++ @derived) do
          {_, 0} -> :ok
          {out, _} -> {:error, "committing the regenerated files failed in #{dir}:\n" <> out}
        end
    end
  end

  defp resolve(text, marker, pick) do
    {out, conflict?} = walk(String.split(text, "\n"), marker, pick, [], false)
    {if(conflict?, do: :conflict, else: :ok), Enum.join(out, "\n")}
  end

  defp walk([], _marker, _pick, acc, conflict?), do: {Enum.reverse(acc), conflict?}

  defp walk([line | rest], marker, pick, acc, conflict?) do
    if marker?(line, "<", marker) do
      {hunk, rest} =
        hunk(rest, marker, %{ours: [], base: [], theirs: [], side: :ours, raw: [line]})

      sides = for side <- [:base, :ours, :theirs], do: Enum.reverse(hunk[side])

      case pick.(sides) do
        {:ok, lines} -> walk(rest, marker, pick, Enum.reverse(lines, acc), conflict?)
        :conflict -> walk(rest, marker, pick, Enum.reverse(Enum.reverse(hunk.raw), acc), true)
      end
    else
      walk(rest, marker, pick, [line | acc], conflict?)
    end
  end

  defp hunk([line | rest], marker, h) do
    h = %{h | raw: [line | h.raw]}

    cond do
      marker?(line, ">", marker) -> {h, rest}
      marker?(line, "|", marker) -> hunk(rest, marker, %{h | side: :base})
      marker?(line, "=", marker) -> hunk(rest, marker, %{h | side: :theirs})
      true -> hunk(rest, marker, Map.update!(h, h.side, &[line | &1]))
    end
  end

  defp marker?(line, char, marker) do
    String.starts_with?(line, String.duplicate(char, marker)) and
      not String.starts_with?(line, String.duplicate(char, marker + 1))
  end

  defp pick(sides) do
    [base, ours, theirs] = Enum.map(sides, &blocks/1)
    keys = Enum.map(base, &key/1)

    if Enum.map(ours, &key/1) == keys and Enum.map(theirs, &key/1) == keys do
      Enum.zip([base, ours, theirs])
      |> Enum.reduce_while([], fn {b, o, t}, acc ->
        case block(b, o, t) do
          nil -> {:halt, :conflict}
          lines -> {:cont, Enum.reverse(lines, acc)}
        end
      end)
      |> case do
        :conflict -> :conflict
        lines -> {:ok, Enum.reverse(lines)}
      end
    else
      :conflict
    end
  end

  defp block(_b, same, same), do: same
  defp block(b, b, t), do: if(ticked?(b, t), do: t)
  defp block(b, o, b), do: if(ticked?(b, o), do: o)
  defp block(_b, _o, _t), do: nil

  defp ticked?([first | notes], [line | more]) do
    with %{"box" => " "} = was <- Regex.named_captures(@box, first),
         %{"box" => box} = now when box != " " <- Regex.named_captures(@box, line) do
      Map.delete(was, "box") == Map.delete(now, "box") and List.starts_with?(more, notes)
    else
      _ -> false
    end
  end

  defp ticked?(_base, _side), do: false

  defp blocks(lines) do
    lines
    |> Enum.reduce([], fn line, acc ->
      case acc do
        [[first | _] = block | done] when line != "" ->
          if task?(first) and not task?(line) and String.match?(line, ~r/\A\s/),
            do: [block ++ [line] | done],
            else: [[line] | acc]

        _ ->
          [[line] | acc]
      end
    end)
    |> Enum.reverse()
  end

  defp task?(line), do: Regex.match?(@box, line)

  defp key([first | _]) do
    case Regex.named_captures(@box, first) do
      %{"head" => head, "tail" => tail} -> {:task, head, tail}
      nil -> {:line, first}
    end
  end

  defp write(dir, name, text) do
    path = Path.join(dir, Atom.to_string(name))
    File.write!(path, text)
    path
  end

  defp git(dir, args, env \\ []),
    do: System.cmd("git", ["-C", dir | args], env: env, stderr_to_stdout: true)
end
