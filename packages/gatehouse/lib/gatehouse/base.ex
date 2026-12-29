defmodule Gatehouse.Base do
  @moduledoc """
  The base ref every diff check compares against (`verification/FR-1003`):
  `mix gatehouse.run --base REF` when given, else `GATEHOUSE_BASE`, else the
  `base:` setting of `.gatehouse.exs`, else the origin default branch, and
  the local `main` only without one (`testing/FR-1556`; `resolve/1` names which).
  A check compares the working tree, plus
  the files git does not track and does not ignore, with the commit where
  HEAD left the ref (`git merge-base REF HEAD`). Commits the ref gained
  after that are not the work's. When `REF@{upstream}` exists, the diff
  starts from where HEAD left the nearer of the two, or from a merge of
  both forks when neither descends from the other (the ref's fork when it
  conflicts), so commits HEAD holds from either are not the work's.
  During a merge, HEAD counts `MERGE_HEAD` as its parent.

  When the checkout is on the base branch, or a detached HEAD is the base
  commit, a diff against the base is only what is staged, and the checks
  end `skipped` with `skip/2`'s reason.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Config

  @type change :: {:added | :modified | :deleted, String.t()}

  @type source :: :flag | :env | :config | :default

  @env "GATEHOUSE_BASE"

  @doc "The base ref for the project at `root`."
  @spec ref(Path.t()) :: String.t()
  def ref(root \\ Config.root()), do: root |> resolve() |> elem(0)

  @doc """
  The base ref for the project at `root` and the source that gave it
  (`testing/FR-1214`), in this order: the `--base` flag (`:flag`), the
  `GATEHOUSE_BASE` environment variable (`:env`), the `base:` setting of
  `.gatehouse.exs` (`:config`), then `:default`: `origin/HEAD`, else
  `origin/main`, else the local `main` (`testing/FR-1556`). No other variable
  decides the base, so a product's stale variable cannot override the repository.
  """
  @spec resolve(Path.t()) :: {String.t(), source()}
  def resolve(root \\ Config.root()) do
    cond do
      flag = Config.override(:base) -> {flag, :flag}
      env = env() -> {env, :env}
      setting = Config.get(:base, nil, root) -> {setting, :config}
      true -> {default(root), :default}
    end
  end

  defp default(root),
    do: Gatehouse.SourceCache.once({__MODULE__, :default, root}, fn _ -> find_default(root) end)

  defp find_default(root) do
    head =
      case git(root, ["symbolic-ref", "-q", "--short", "refs/remotes/origin/HEAD"]) do
        {:ok, ref} -> [ref]
        {:error, _} -> []
      end

    Enum.find(head ++ ["origin/main"], "main", &remote_ref?(root, &1))
  end

  defp remote_ref?(root, ref),
    do: match?({:ok, _}, git(root, ["rev-parse", "--verify", "-q", "refs/remotes/" <> ref]))

  @doc """
  Why a run would judge two bases, or `nil` (`testing/FR-1556`): `GATEHOUSE_BASE`
  and the product's own variable, which `base_env:` of `.gatehouse.exs` names,
  are both set and differ.
  """
  @spec disagreement(Path.t()) :: String.t() | nil
  def disagreement(root \\ Config.root()) do
    with name when is_binary(name) <- Config.get(:base_env, nil, root),
         ours when is_binary(ours) <- env(),
         theirs when theirs not in [nil, "", ours] <- Config.env(name) do
      "two bases in one run: #{@env}=#{ours} and #{name}=#{theirs}; unset one or give both the same ref"
    else
      _one_base -> nil
    end
  end

  @doc "The value of `GATEHOUSE_BASE`, or `nil` when unset or empty."
  @spec env() :: String.t() | nil
  def env do
    value =
      case Config.override(:base_env) do
        nil -> Gatehouse.Config.env(@env)
        :unset -> nil
        set -> to_string(set)
      end

    if value in [nil, ""], do: nil, else: value
  end

  @doc "How a person reads a source: `--base`, `GATEHOUSE_BASE`, `.gatehouse.exs` or `default`."
  @spec source_label(source()) :: String.t()
  def source_label(:flag), do: "--base"
  def source_label(:env), do: @env
  def source_label(:config), do: ".gatehouse.exs"
  def source_label(:default), do: "default"

  @doc """
  The line a diff gate prints once per run (`testing/FR-1215`):
  `base: REF (from SOURCE)`.
  """
  @spec describe(Path.t()) :: String.t()
  def describe(root \\ Config.root()) do
    case Config.override(:base_mirror) do
      %{} = mirror ->
        short = String.slice(mirror.commit, 0, 9)

        "base: #{mirror.ref} at #{short}, the mirror of #{mirror.branch} " <>
          "(from #{mirror.source}), fetched #{mirror.fetched}"

      other ->
        {ref, source} = resolve(root)
        suffix = if other == :none, do: ", no mirror", else: ""
        "base: #{ref} (from #{source_label(source)})" <> suffix
    end
  end

  @doc """
  The base a pass line names (`testing/FR-1235`): `REF at COMMIT` and where
  the ref came from, the mirror's fetch time, or "no mirror".
  """
  @spec named(Path.t()) :: String.t()
  def named(root \\ Config.root()) do
    case Config.override(:base_mirror) do
      %{} = mirror ->
        "#{mirror.ref} at #{short(mirror.commit)} (mirror of #{mirror.branch}, from #{mirror.source}, fetched #{mirror.fetched})"

      other ->
        {ref, source} = resolve(root)

        commit =
          case git(root, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]) do
            {:ok, sha} -> short(sha)
            {:error, _} -> "unknown"
          end

        suffix = if other == :none, do: ", no mirror", else: ""
        "#{ref} at #{commit} (from #{source_label(source)}#{suffix})"
    end
  end

  defp short(sha), do: String.slice(sha, 0, 9)

  @fetch_ttl 600

  @doc """
  The mirror a recorded gate judges against (`testing/FR-1234`): the upstream
  ref of the resolved base branch after a fetch no older than ten minutes.

  Returns `{:ok, nil}` when the base has no upstream (the base is used as it
  is, "no mirror"), `{:ok, %{ref, branch, commit, fetched, source}}` when the
  mirror is fresh and the local branch is not behind it,
  `{:behind, local, upstream, text}` when the local branch is strictly behind
  the upstream ref (`testing/FR-1316`), and `{:error, text}` when the fetch
  fails with a last fetch older than ten minutes. `fetch_age:` (seconds)
  stands in for the age of `FETCH_HEAD`; `nil` fetches whatever its age.
  """
  @spec mirror(Path.t(), keyword()) ::
          {:ok, map() | nil}
          | {:behind, String.t(), String.t(), String.t()}
          | {:error, String.t()}
  def mirror(root \\ Config.root(), opts \\ []) do
    {branch, source} = local_branch(root)

    case upstream(root, branch) do
      nil -> {:ok, nil}
      {remote, ref} -> mirror(root, branch, source, remote, ref, opts)
    end
  end

  # The default is a mirror ref already; what can be behind it is the local
  # branch of the same name (`testing/FR-1234`).
  defp local_branch(root) do
    case resolve(root) do
      {"origin/" <> branch, :default} -> {branch, :default}
      resolved -> resolved
    end
  end

  defp mirror(root, branch, source, remote, ref, opts) do
    age = Keyword.get_lazy(opts, :fetch_age, fn -> fetch_age(root) end)

    with {:ok, age} <- refresh(root, remote, age),
         {:ok, local} <- git(root, ["rev-parse", "--verify", "-q", branch <> "^{commit}"]),
         {:ok, up} <- git(root, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]),
         :ok <- not_behind(root, branch, ref, local, up, remote, opts) do
      fetched = DateTime.utc_now() |> DateTime.add(-age) |> Calendar.strftime("%H:%M:%SZ")

      {:ok,
       %{
         ref: ref,
         branch: branch,
         commit: up,
         fetched: fetched,
         source: source_label(source)
       }}
    end
  end

  defp refresh(_root, _remote, age) when is_integer(age) and age < @fetch_ttl, do: {:ok, age}

  defp refresh(root, remote, age) do
    case git(root, ["fetch", "-q", remote, "+refs/heads/*:refs/remotes/#{remote}/*", "--prune"]) do
      {:ok, _out} ->
        {:ok, 0}

      {:error, why} ->
        {:error,
         "the fetch of #{remote} failed (#{why}) and the last fetch is " <>
           "#{minutes(age)} old, past the ten minutes a recorded verdict allows; " <>
           "restore the connection to #{remote} or run `git -C #{root} fetch #{remote}`"}
    end
  end

  defp minutes(nil), do: "more than ten minutes"
  defp minutes(age), do: "#{div(age, 60)} minutes"

  defp not_behind(root, branch, ref, local, up, remote, opts) do
    if local != up and ancestor?(root, local, up) do
      {:behind, local, up,
       "the local #{branch} is at #{String.slice(local, 0, 9)} and #{ref} is at #{String.slice(up, 0, 9)}, " <>
         "ahead of it: a verdict judged against the stale base would be false; run " <>
         update_command(root, branch, remote)}
    else
      ahead_or_ok(root, branch, ref, local, up, remote, opts)
    end
  end

  # `testing/FR-1320`: a local base ahead of its mirror, or diverged from
  # it, makes every step judge commits the mirror does not hold.
  defp ahead_or_ok(_root, _branch, _ref, same, same, _remote, _opts), do: :ok

  defp ahead_or_ok(root, branch, ref, local, up, remote, opts) do
    ahead = count(root, up <> ".." <> local)
    behind = count(root, local <> ".." <> up)

    ok? =
      Keyword.get_lazy(opts, :ahead_ok, fn ->
        Gatehouse.Config.env("GATEHOUSE_MIRROR_AHEAD_OK") == "1"
      end)

    cond do
      behind == 0 and git(root, ["rev-parse", "--abbrev-ref", "HEAD"]) == {:ok, branch} ->
        :ok

      behind == 0 and ok? ->
        Mix.shell().info(
          "warning: the local #{branch} is #{ahead} commits ahead of #{ref} " <>
            "(GATEHOUSE_MIRROR_AHEAD_OK=1); steps judge against #{ref}"
        )

        :ok

      true ->
        {:error, diverged_message(branch, ref, local, up, {ahead, behind}, remote)}
    end
  end

  defp count(root, range) do
    case git(root, ["rev-list", "--count", range]) do
      {:ok, n} -> String.to_integer(n)
      _error -> 0
    end
  end

  defp diverged_message(branch, ref, local, up, {ahead, behind}, remote) do
    kind = if behind == 0, do: "ahead of", else: "diverged from"

    "the local #{branch} at #{String.slice(local, 0, 9)} is #{kind} #{ref} at #{String.slice(up, 0, 9)} " <>
      "(#{ahead} commits in #{ref}..#{branch}, #{behind} in #{branch}..#{ref}): steps would judge " <>
      "commits the mirror does not hold; run `git branch --set-upstream-to=#{remote}/#{branch} #{branch}` " <>
      "if #{remote} is not where the landing pushes, or fetch and move #{branch} to #{ref}"
  end

  # ⚠️ A branch checked out in a worktree moves by a fast-forward merge there, any other
  # by a fetch into the branch.
  defp update_command(root, branch, remote) do
    fetch = "`git -C #{root} fetch #{remote}`"

    case checked_out_at(root, branch) do
      nil ->
        fetch <> " and then `git -C #{root} fetch #{remote} #{branch}:#{branch}`"

      path ->
        fetch <> " and then `git -C #{path} merge --ff-only #{remote}/#{branch}`"
    end
  end

  defp checked_out_at(root, branch) do
    with {:ok, text} <- git(root, ["worktree", "list", "--porcelain"]) do
      text
      |> String.split("\n\n", trim: true)
      |> Enum.find_value(fn block ->
        lines = String.split(block, "\n", trim: true)

        with true <- "branch refs/heads/#{branch}" in lines,
             "worktree " <> path <- Enum.find(lines, &String.starts_with?(&1, "worktree ")) do
          path
        else
          _ -> nil
        end
      end)
    else
      _ -> nil
    end
  end

  defp upstream(root, branch) do
    with {:ok, line} <-
           git(root, [
             "for-each-ref",
             "--format=%(upstream:remotename) %(upstream:short)",
             "refs/heads/" <> branch
           ]),
         [remote, ref] when remote not in ["", "."] <- String.split(line, " ", parts: 2) do
      {remote, ref}
    else
      _none -> nil
    end
  end

  defp fetch_age(root) do
    with {:ok, path} <- git(root, ["rev-parse", "--git-path", "FETCH_HEAD"]),
         {:ok, %{mtime: mtime}} <- File.stat(Path.expand(path, root), time: :posix) do
      max(System.os_time(:second) - mtime, 0)
    else
      _none -> nil
    end
  end

  @doc """
  A warning when `GATEHOUSE_BASE` is set and differs from the `base:` setting
  of `.gatehouse.exs` (or from the default without one), else `nil`
  (`testing/FR-1215`).
  """
  @spec override_warning(Path.t()) :: String.t() | nil
  def override_warning(root \\ Config.root()) do
    setting = Config.get(:base, nil, root) || default(root)

    case env() do
      nil -> nil
      ^setting -> nil
      value -> "warning: #{@env}=#{value} differs from the base #{setting} of .gatehouse.exs"
    end
  end

  @doc """
  Runs `fun` with `ref` as the base a caller named (`--base`); `nil` changes
  nothing. The ref is scoped to the caller and the processes that name it,
  so another run on the node keeps its own base.
  """
  @spec with_ref(String.t() | nil, (-> result)) :: result when result: term()
  def with_ref(nil, fun), do: fun.()

  def with_ref(ref, fun), do: Config.with_scoped(:base, ref, fun)

  @doc """
  Why a diff check at `root` does not look, or `nil` when it does: `root`
  is no git checkout, the current branch is `ref`, or a detached HEAD is
  the commit `ref` names. A named branch cut from the base and not yet
  committed to is checked.
  """
  @spec skip(Path.t(), String.t()) :: String.t() | nil
  def skip(root, ref) do
    if git(root, ["rev-parse", "--is-inside-work-tree"]) == {:ok, "true"},
      do: on_base(root, ref),
      else: "not a git checkout"
  end

  # ⚠️ A named branch cut from the base and not yet committed to is not the base: its first
  # commit is checked.
  defp on_base(root, ref) do
    case git(root, ["rev-parse", "--abbrev-ref", "HEAD"]) do
      {:ok, ^ref} -> "the branch is the base #{ref}"
      {:ok, "HEAD"} -> if same_commit?(root, ref), do: "HEAD is the base #{ref}"
      _other -> nil
    end
  end

  defp same_commit?(root, ref) do
    with {:ok, head} <- git(root, ["rev-parse", "HEAD"]),
         {:ok, base} <- git(root, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]) do
      head == base
    else
      _ -> false
    end
  end

  @doc """
  The files under `root` that differ from where HEAD left `ref`, relative to `root` and
  sorted: what the working tree adds, changes or deletes, with every
  untracked file not ignored as added. A rename is a deletion and an addition.
  """
  @spec changes(Path.t(), String.t()) :: {:ok, [change()]} | {:error, String.t()}
  def changes(root, ref) do
    with {:ok, fork} <- fork(root, ref), do: changes_since(root, fork)
  end

  @doc """
  `changes/2` from `commit` instead of the base's fork point
  (`verification/FR-1302`).
  """
  @spec changes_since(Path.t(), String.t()) :: {:ok, [change()]} | {:error, String.t()}
  def changes_since(root, fork) do
    with {:ok, diff} <-
           git(root, ["diff", "--name-status", "--no-renames", "--relative", fork, "--"]),
         {:ok, new} <- git(root, ["ls-files", "--others", "--exclude-standard"]) do
      tracked =
        for line <- String.split(diff, "\n", trim: true),
            [status, path] = String.split(line, "\t", parts: 2),
            do: {kind(status), path}

      untracked = for path <- String.split(new, "\n", trim: true), do: {:added, path}
      {:ok, Enum.sort_by(Enum.uniq(tracked ++ untracked), &elem(&1, 1))}
    end
  end

  defp kind("A" <> _), do: :added
  defp kind("D" <> _), do: :deleted
  defp kind(_status), do: :modified

  @doc """
  The zero-context diff of `paths` under `root` against where HEAD left `ref`, the format
  `Gatehouse.SourceRules.TestHygiene`'s rows read; an untracked file is not
  in it.
  """
  @spec diff(Path.t(), String.t(), [String.t()]) :: {:ok, String.t()} | {:error, String.t()}
  def diff(_root, _ref, []), do: {:ok, ""}

  def diff(root, ref, paths) do
    with {:ok, fork} <- fork(root, ref), do: diff_since(root, fork, paths)
  end

  @doc "`diff/3` from `commit` instead of the base's fork point (`verification/FR-1302`)."
  @spec diff_since(Path.t(), String.t(), [String.t()]) :: {:ok, String.t()} | {:error, String.t()}
  def diff_since(_root, _commit, []), do: {:ok, ""}

  def diff_since(root, commit, paths) do
    git(
      root,
      ["diff", "--unified=0", "--no-color", "--no-ext-diff", "--no-renames", "--relative", commit] ++
        ["--" | paths]
    )
  end

  @doc """
  The last person commit between where HEAD left `ref` and HEAD that touched
  `path`, as `{sha, person}`, or `nil` (`verification/FR-1302`). A person
  commit has one parent and the trailers `Approved-By: person`,
  `Approval-Rule: by-name` and a non-empty `Person:` whose email authored it
  and is in `persons:` at the base (`verification/FR-9138`).
  """
  @spec person_commit(Path.t(), String.t(), String.t()) :: {String.t(), String.t()} | nil
  def person_commit(root, ref, path) do
    with {:ok, fork} <- fork(root, ref),
         {:ok, log} <-
           git(root, [
             "log",
             "--no-merges",
             "--format=%H%x1f%P%x1f%ae%x1f%(trailers:only,unfold)%x1e",
             fork <> "..HEAD",
             "--",
             path
           ]) do
      persons = Gatehouse.Ceilings.persons(root, ref)

      log
      |> String.split("\x1e", trim: true)
      |> Enum.find_value(&person(&1, persons))
    else
      _ -> nil
    end
  end

  @doc """
  The last commit between where HEAD left `ref` and HEAD that touched
  `path` and has one parent, as `{sha, trailers}` with each trailer's key
  in lower case, or `nil` (`verification/FR-1423`).
  """
  @spec last_commit_trailers(Path.t(), String.t(), String.t()) ::
          {String.t(), %{String.t() => String.t()}} | nil
  def last_commit_trailers(root, ref, path) do
    with {:ok, fork} <- fork(root, ref),
         {:ok, log} <-
           git(root, [
             "log",
             "--no-merges",
             "-1",
             "--format=%H%x1f%(trailers:only,unfold)",
             fork <> "..HEAD",
             "--",
             path
           ]),
         [sha, trailers] <- String.split(String.trim(log), "\x1f", parts: 2) do
      {sha, trailer_fields(trailers)}
    else
      _ -> nil
    end
  end

  @doc """
  The person `trailers` name when they hold the full person set of
  `verification/FR-1302` (`Approved-By: person`, `Approval-Rule: by-name`,
  a non-empty `Person:`), else `nil`.
  """
  @spec person_trailers(%{String.t() => String.t()}) :: String.t() | nil
  def person_trailers(%{"approved-by" => "person", "approval-rule" => "by-name"} = fields) do
    case fields["person"] do
      person when person not in [nil, ""] -> person
      _ -> nil
    end
  end

  def person_trailers(_fields), do: nil

  defp person(entry, persons) do
    with [sha, parents, author, trailers] <- String.split(String.trim(entry), "\x1f", parts: 4),
         [_one] <- String.split(parents),
         person when person != nil <- person_trailers(trailer_fields(trailers)),
         true <- Gatehouse.Person.listed_author?(person, author, persons) do
      {sha, person}
    else
      _ -> nil
    end
  end

  @doc """
  The last instruction commit between where HEAD left `ref` and HEAD whose
  `Covers:` names `path`, as `{sha, person, words}`, or `nil`. An
  instruction commit has one parent and the trailers `Approved-By: person`,
  `Approval-Rule: instruction`, a non-empty `Person:`, `Instruction:` with
  the person's words, and `Covers:` with comma-separated globs; the
  `Person:` email authored it and is in `persons:` at the base
  (`verification/FR-9138`).
  """
  @spec instruction(Path.t(), String.t(), String.t()) ::
          {String.t(), String.t(), String.t()} | nil
  def instruction(root, ref, path) do
    with {:ok, fork} <- fork(root, ref),
         {:ok, log} <-
           git(root, [
             "log",
             "--no-merges",
             "--format=%H%x1f%P%x1f%ae%x1f%(trailers:only,unfold)%x1e",
             fork <> "..HEAD"
           ]) do
      persons = Gatehouse.Ceilings.persons(root, ref)

      log
      |> String.split("\x1e", trim: true)
      |> Enum.find_value(&instructed(&1, path, persons))
    else
      _ -> nil
    end
  end

  defp instructed(entry, path, persons) do
    with [sha, parents, author, trailers] <- String.split(String.trim(entry), "\x1f", parts: 4),
         [_one] <- String.split(parents),
         fields = trailer_fields(trailers),
         "person" <- fields["approved-by"],
         "instruction" <- fields["approval-rule"],
         person when person not in [nil, ""] <- fields["person"],
         true <- Gatehouse.Person.listed_author?(person, author, persons),
         words when words not in [nil, ""] <- fields["instruction"],
         globs = String.split(fields["covers"] || "", ",", trim: true) |> Enum.map(&String.trim/1),
         true <- Gatehouse.Glob.match?(globs, path) do
      {sha, person, words}
    else
      _ -> nil
    end
  end

  defp trailer_fields(text) do
    for line <- String.split(text, "\n", trim: true),
        [key, value] <- [String.split(line, ":", parts: 2)],
        into: %{},
        do: {key |> String.trim() |> String.downcase(), String.trim(value)}
  end

  @doc "The text of `rel` under `root` where HEAD left `ref`, or `:error` when that commit holds none."
  @spec show(Path.t(), String.t(), String.t()) :: {:ok, String.t()} | :error
  def show(root, ref, rel) do
    with {:ok, fork} <- fork(root, ref),
         {text, 0} <-
           System.cmd("git", ["show", "#{fork}:./#{rel}"], cd: root, stderr_to_stdout: true) do
      {:ok, text}
    else
      _missing -> :error
    end
  end

  @doc """
  The `inputs` of a step that diffs against the base (`testing/FR-1186/S3`):
  the tree of the commit its diff starts from, or the reason it does not
  look. The tree, not the commit, so a merged fork made afresh on each call
  keeps its key; a base that advances past HEAD's fork moves nothing.
  """
  @spec inputs(Path.t()) :: String.t()
  def inputs(root \\ Config.root()) do
    ref = ref(root)

    with nil <- skip(root, ref),
         {:ok, fork} <- fork(root, ref),
         {:ok, tree} <- git(root, ["rev-parse", fork <> "^{tree}"]) do
      "fork tree " <> tree
    else
      {:error, reason} -> "no fork: " <> reason
      reason -> "skipped: " <> reason
    end
  end

  @doc "The commit where HEAD left `ref`, which every diff against the base starts from."
  @spec fork(Path.t(), String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def fork(root, ref),
    do:
      Gatehouse.SourceCache.once({__MODULE__, :fork, root, ref}, fn _ -> find_fork(root, ref) end)

  # Once per run: `test_integrity` asks it for every changed test file
  # (`testing/FR-1055`).
  defp find_fork(root, ref) do
    heads = heads(root)

    with {:ok, _sha} <- git(root, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]),
         {:ok, fork} <- git(root, ["merge-base", ref | heads]) do
      {:ok, nearer(root, ref, heads, fork)}
    else
      {:error, _} ->
        {:error,
         "the base #{ref} is no commit HEAD shares here; name it with `base:` in " <>
           ".gatehouse.exs or `mix gatehouse.run GATE --base REF`"}
    end
  end

  defp heads(root) do
    case git(root, ["rev-parse", "--verify", "-q", "MERGE_HEAD"]) do
      {:ok, _merging} -> ["HEAD", "MERGE_HEAD"]
      {:error, _} -> ["HEAD"]
    end
  end

  defp nearer(root, ref, heads, fork) do
    with {:ok, upstream} <- git(root, ["rev-parse", "--verify", "-q", ref <> "@{upstream}"]),
         {:ok, other} <- git(root, ["merge-base", upstream | heads]) do
      cond do
        ancestor?(root, fork, other) -> other
        ancestor?(root, other, fork) -> fork
        true -> merged(root, fork, other)
      end
    else
      _no_upstream_fork -> fork
    end
  end

  defp ancestor?(root, a, b),
    do: match?({:ok, _}, git(root, ["merge-base", "--is-ancestor", a, b]))

  defp merged(root, fork, other) do
    with {:ok, tree} <- git(root, ["merge-tree", "--write-tree", fork, other]),
         {:ok, commit} <-
           git(root, [
             "-c",
             "user.name=gatehouse",
             "-c",
             "user.email=gatehouse@localhost",
             "commit-tree",
             tree,
             "-p",
             fork,
             "-p",
             other,
             "-m",
             "base"
           ]) do
      commit
    else
      _conflict -> fork
    end
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim_trailing(out)}
      {out, _} -> {:error, "git #{hd(args)} failed: " <> String.trim(out)}
    end
  end
end
