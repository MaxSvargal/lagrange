defmodule Lagrange.Storage.Repository.Write do
  @moduledoc """
  What writes a project's history: creating the repository, committing,
  fetching a commit between repositories, publishing a ref and counting the
  commits a workspace holds past the one it last published, and checking out
  a slot.

  Called through `Lagrange.Storage.Repository`, whose moduledoc states the rules
  every part keeps.
  """
  @moduledoc tier: :internal

  alias Lagrange.Storage.Author
  alias Lagrange.Storage.Repository
  alias Lagrange.Storage.Repository.Availability
  alias Lagrange.Storage.Repository.Read

  # A workspace's first branch is named by the platform rather than by whatever
  # `init.defaultBranch` the host would have used -- which is moot given the
  # config pinning above, but a materialization that merges into a branch has to
  # know its name without asking.
  @initial_branch "main"

  # `priv/static` whole: the studio's workspace hides the same four paths
  # from the code view, so a builder's history should not show them either.
  #
  # ⚠️ `build/4` still lands generated files here: `update-index --cacheinfo`
  # ignores ignore rules. This keeps a container `mix compile` out of checkpoints.
  @project_gitignore """
  # The platform writes this file once, when it makes the workspace a
  # repository. It is your project's file: change it as you like.
  /_build/
  /deps/
  /priv/static/
  node_modules/
  *.beam
  erl_crash.dump
  npm-debug.log
  .elixir_ls/
  """

  @secrets ~w(.lagrange-app.env .lagrange-db.env .axonn-app.env .axonn-db.env)

  # Not committed, and not the project's concern: what the platform itself
  # leaves in a workspace.
  @platform_exclude """
  # Written by the platform: its own files, kept out of your history and
  # out of your project's .gitignore.
  .agent-home/
  .lagrange-app.env
  .lagrange-db.env
  .lagrange/renders/
  .lagrange/scaffold.json
  .axonn-app.env
  .axonn-db.env
  .axonn/renders/
  .axonn/scaffold.json
  """

  @doc """
  Makes `root` a git repository holding one commit of whatever it currently
  contains, and does nothing when it already is one.

  Idempotent by construction: the first question is whether `root` is
  itself the top of a repository, and `git init` runs only when it is not. Two
  calls leave the same `HEAD`.

  ## The ignore rules go in with the baseline

  A workspace with no `.gitignore` gets one, committed as part of that first
  commit, covering `_build`, `deps`, `priv/static`, `node_modules` and the rest
  of a Phoenix project's build output; a workspace that already has one keeps
  it. `.git/info/exclude` gets the platform's own entries, uncommitted, because
  they are not the project's business.

  ## ⚠️ Why the baseline commit is allowed to be empty

  A workspace is materialized into, and a materialization is a merge. A
  merge needs a base. An empty directory that got no commit would have no `HEAD`
  for the first generated commit to be parented on, and the first thing anyone
  did to that workspace would be the thing that could not be merged.
  """
  @spec ensure(String.t()) ::
          {:ok, String.t()}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | Repository.ignore_rules()
             | {:not_a_directory, String.t()}}
  def ensure(root) when is_binary(root) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         {:ok, ready} <- established(expanded),
         :ok <- write_platform_exclude(ready) do
      {:ok, ready}
    end
  end

  defp established(root) do
    if repository?(root), do: {:ok, root}, else: initialize(root)
  end

  @doc """
  Stages everything under `root` and commits it as `author`.

  The author is an argument with no default. `{:error, :nothing_to_commit}`
  when the working tree is already committed -- a caller that wants a commit
  regardless is asking for a baseline, which is `ensure/1`'s job and not this
  one's.
  """
  @spec commit(String.t(), String.t(), Repository.author()) ::
          {:ok, String.t()}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}
             | :nothing_to_commit}
  def commit(root, message, %Author{} = author)
      when is_binary(root) and is_binary(message) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         {:ok, _} <- Repository.git(expanded, ["add", "--all", "."]),
         {:ok, _} <-
           Repository.git(expanded, ["rm", "--cached", "-q", "--ignore-unmatch", "--" | @secrets]),
         :ok <- Repository.staged(expanded),
         {:ok, _} <- Repository.git(expanded, commit_args(message, author)) do
      Read.head(expanded)
    end
  end

  @doc """
  Fetches one commit out of `source` and into `root`.

  An environment's workspace is keyed by environment id
  (`Lagrange.Storage.Filesystem.workspace_path/1`), so a staging workspace shares
  no history with the development one it is published from. The artifact is a
  commit, and moving it is `git fetch --no-tags <source> <sha>` run inside the
  target: both roots are under the same tenant root, so this is a local object
  transfer and no network is involved.

  `--no-tags`, because the artifact is one commit and its ancestry. A tag from
  the development workspace landing in a deployment target is somebody's
  bookmark arriving somewhere nobody asked for it.

  Answers `{:ok, sha}` with the commit present in `root`'s object database and
  nothing else moved: no ref is written and the working tree is untouched, so
  a fetch whose publish never happens leaves a target workspace serving what it
  was serving. `publish_ref/3` is the step that lands it.

  ## ⚠️ The source is asked first, and the answer is named

  `{:error, {:commit_not_found, sha}}` when `source` does not hold `sha`,
  which is an answer about the two histories rather than git failing -- the
  same distinction `show/3` draws with `{:absent_at, id, path}`: a caller
  that has to tell *this artifact is not in that workspace* from *git could
  not run* cannot do it by matching git's English, which changes between
  versions and is translated.
  """
  @spec fetch_commit(String.t(), String.t(), String.t()) ::
          {:ok, String.t()}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}
             | {:not_a_commit_id, String.t()}
             | {:commit_not_found, String.t()}}
  def fetch_commit(root, source, sha)
      when is_binary(root) and is_binary(source) and is_binary(sha) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         {:ok, from} <- Repository.directory(source),
         :ok <- Repository.commit_id(sha),
         :ok <- Repository.present(from, sha),
         {:ok, _} <- Repository.git(expanded, ["fetch", "--no-tags", from, sha]),
         :ok <- Repository.present(expanded, sha) do
      {:ok, sha}
    end
  end

  @doc """
  Points `ref` at `sha` in `root` and checks it out, so the workspace's tree
  **is** the artifact's tree.

  The commit has to be in `root` already -- `fetch_commit/3` is what puts it
  there -- and a `sha` this repository does not hold is
  `{:error, {:commit_not_found, sha}}` rather than a checkout of something
  else.

  ## ⚠️ `ref` must name a branch, and that is not a formality

  A target workspace is a working tree, and a working tree with a detached
  `HEAD` is one where every later question about *what is this environment
  serving* has to be asked of a commit id instead of a name. `git
  symbolic-ref` refuses to point `HEAD` outside `refs/heads/` anyway. A ref
  anywhere else is `{:error, {:not_a_branch_ref, ref}}`.

  ## ⚠️ `reset --hard`, and the workspace is not asked for its opinion

  `merge/2` refuses a dirty workspace because a merge that fails there cannot
  be undone honestly. This is the opposite case: the target holds no
  uncommitted work anyone wants, because nobody edits a deployment target --
  the platform publishes into it. So whatever is in the tree is replaced by the
  artifact's tree, which is the only reading of *this environment is running
  that artifact* that stays true after the second publish.
  """
  @spec publish_ref(String.t(), String.t(), String.t()) ::
          {:ok, String.t()}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}
             | {:not_a_commit_id, String.t()}
             | {:not_a_branch_ref, String.t()}
             | {:commit_not_found, String.t()}}
  def publish_ref(root, ref, sha)
      when is_binary(root) and is_binary(ref) and is_binary(sha) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         :ok <- Repository.commit_id(sha),
         :ok <- branch_ref(ref),
         :ok <- Repository.present(expanded, sha),
         {:ok, _} <- Repository.git(expanded, ["update-ref", ref, sha]),
         {:ok, _} <- Repository.git(expanded, ["symbolic-ref", "HEAD", ref]),
         {:ok, _} <- Repository.git(expanded, ["reset", "--hard", sha]) do
      {:ok, sha}
    end
  end

  @doc """
  Makes the slot worktree `root/.slots/<slot>` hold exactly `sha`'s tree.

  A slot is a `git worktree` of `root`, detached, so it shares the object
  store the build just fetched into and costs one tree write. The first call
  creates it; later calls move it. `.slots/` is added to the root's
  `.git/info/exclude`, so the root's own status never lists the slots.

  ⚠️ `clean -fdq` without `-x`: the ignored `_build` and `deps` are the slot's
  compiled state, and deleting them compiles every dependency cold.

  ⚠️ An untracked `mix.lock` is kept: a commit without one builds from the
  supplied lock, which the migrate phase must still find. A tracked lock
  still overwrites it, since the checkout is `--force`.
  """
  @spec checkout_slot(String.t(), String.t(), String.t()) ::
          {:ok, String.t()}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}
             | {:not_a_commit_id, String.t()}
             | {:not_a_slot, String.t()}
             | {:commit_not_found, String.t()}}
  def checkout_slot(root, slot, sha)
      when is_binary(root) and is_binary(slot) and is_binary(sha) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         :ok <- slot_name(slot),
         :ok <- Repository.commit_id(sha),
         :ok <- Repository.present(expanded, sha),
         :ok <- exclude_slots(expanded),
         {:ok, _} <- move_slot(expanded, Path.join([expanded, ".slots", slot]), sha) do
      {:ok, sha}
    end
  end

  defp slot_name(slot) when slot in ["a", "b"], do: :ok
  defp slot_name(slot), do: {:error, {:not_a_slot, slot}}

  defp exclude_slots(root) do
    exclude = Path.join([root, ".git", "info", "exclude"])
    existing = if File.exists?(exclude), do: File.read!(exclude), else: ""

    if String.contains?(existing, "/.slots/") do
      :ok
    else
      File.mkdir_p!(Path.dirname(exclude))
      File.write(exclude, String.trim_trailing(existing) <> "\n/.slots/\n")
    end
  end

  defp move_slot(root, path, sha) do
    if platform_slot?(root, path) do
      with {:ok, _} <- Repository.git(path, ["checkout", "--detach", "--force", sha]) do
        Repository.git(path, ["clean", "-fdq", "-e", "/mix.lock"])
      end
    else
      # A slot directory with no `.git` is one a crash left half made, or one
      # somebody removed by hand. `prune` forgets the registration so `add`
      # can take the name again.
      #
      # ⚠️ So is one whose `.git` or directory the platform does not own (git
      # refuses with "dubious ownership"); re-owning `.git` would hijack the
      # tenant's gitdir pointer, so the slot is made again.
      _ = File.rm_rf(path)
      _ = Repository.git(root, ["worktree", "prune"])
      Repository.git(root, ["worktree", "add", "--detach", "--force", path, sha])
    end
  end

  defp platform_slot?(root, path) do
    with {:ok, %{uid: platform}} <- File.lstat(Path.join(root, ".git")),
         {:ok, %{type: :directory, uid: ^platform}} <- File.lstat(path),
         {:ok, %{type: :regular, uid: ^platform}} <- File.lstat(Path.join(path, ".git")) do
      true
    else
      _ -> false
    end
  end

  @doc """
  How many commits `root`'s `HEAD` is ahead of `sha`.

  Three answers, and they are three different things the surface renders:

  * `{:ok, count}` -- `git rev-list --count <sha>..HEAD`.
  * `{:ok, :never_published}` -- `sha` is `nil`, so the environment has no
    pinned artifact and there is no *since* to count from.
  * `{:ok, :unknown}` -- `sha` is not in this repository. The pin names a
    commit this workspace cannot see, which is a true statement and not a
    count; `0` would say *nothing has changed since you published*, which is
    the one thing nobody knows.

  ## ⚠️ `rev-list --count`, and not `log/3` paged and counted

  `log/3` is per-path and cursor-paginated with no count. Counting through it
  is O(commits) round trips through a cursor built for a single file's history,
  to compute a scalar git already has.

  A reader: it takes no lock and moves no ref, so it is not routed through
  `Lagrange.Storage.Workspace.Session` -- the same rule `status/1` and `head/1`
  follow, and the one the product's call-site boundary test records.
  """
  @spec count_since(String.t(), String.t() | nil) ::
          {:ok, non_neg_integer() | :never_published | :unknown}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}
             | {:not_a_commit_id, String.t()}}
  def count_since(root, nil) when is_binary(root), do: {:ok, :never_published}

  def count_since(root, sha) when is_binary(root) and is_binary(sha) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         :ok <- Repository.commit_id(sha) do
      case Repository.present(expanded, sha) do
        :ok -> counted(expanded, sha)
        {:error, {:commit_not_found, _}} -> {:ok, :unknown}
      end
    end
  end

  defp counted(root, sha) do
    with {:ok, output} <-
           Repository.git(root, ["rev-list", "--count", sha <> "..HEAD"], Repository.pinned(root)) do
      {:ok, output |> String.trim() |> String.to_integer()}
    end
  end

  # See `publish_ref/3`: `git symbolic-ref` refuses `HEAD` outside
  # `refs/heads/`, so a ref anywhere else does not buy a named ref -- it buys a
  # detached one, for a workspace whose whole job is to say what it is running.
  defp branch_ref("refs/heads/" <> name = ref) do
    if name != "" and not String.contains?(name, "..") and not String.starts_with?(name, "-") do
      :ok
    else
      {:error, {:not_a_branch_ref, ref}}
    end
  end

  defp branch_ref(ref), do: {:error, {:not_a_branch_ref, ref}}

  @doc """
  Writes `ref` at `HEAD` unless it exists, and answers the commit it holds
  (`agents/FR-335`).
  """
  @spec keep(String.t(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def keep(root, "refs/lagrange/attempts/" <> _ = ref) when is_binary(root) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root) do
      case Repository.git(expanded, ["rev-parse", "--verify", "--quiet", ref]) do
        {:ok, sha} ->
          {:ok, String.trim(sha)}

        {:error, _absent} ->
          with {:ok, head} <- Read.head(expanded),
               {:ok, _} <- Repository.git(expanded, ["update-ref", ref, head]),
               do: {:ok, head}
      end
    end
  end

  @doc """
  Reverts, in one commit named `subject`, every commit since `start` whose
  origin is not `person`, newest first (`agents/FR-335`).

  Uncommitted work is committed as `author` first. `{:ok, %{commit: sha,
  reverted: n}}`, also when a commit named `subject` already follows
  `start`. On a conflict nothing is left applied and the answer is
  `{:error, {:conflict, paths}}`. With `apply?: false` the reverts are
  tried and undone, and `commit` is the head.
  """
  @spec revert_since(String.t(), String.t(), String.t(), Repository.author(), keyword()) ::
          {:ok, %{commit: String.t(), reverted: non_neg_integer()}} | {:error, term()}
  def revert_since(root, start, subject, %Author{} = author, opts \\ [])
      when is_binary(root) and is_binary(start) and is_binary(subject) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         :ok <- Repository.commit_id(start),
         :ok <- Repository.present(expanded, start),
         :ok <- ancestor(expanded, start),
         :ok <- capture(expanded, author),
         {:ok, done} <- reverted(expanded, start, subject) do
      case done do
        [] -> revert(expanded, start, subject, author, Keyword.get(opts, :apply?, true))
        [sha | _] -> {:ok, %{commit: sha, reverted: 0}}
      end
    end
  end

  defp capture(root, author) do
    case commit(root, "Checkpoint", author) do
      {:ok, _} -> :ok
      {:error, :nothing_to_commit} -> :ok
      error -> error
    end
  end

  defp ancestor(root, start) do
    case Repository.git(root, ["merge-base", "--is-ancestor", start, "HEAD"]) do
      {:ok, _} -> :ok
      {:error, _} -> {:error, {:not_an_ancestor, start}}
    end
  end

  defp reverted(root, start, subject) do
    with {:ok, out} <-
           Repository.git(root, [
             "log",
             "--format=%H",
             "--fixed-strings",
             "--grep=" <> subject,
             start <> "..HEAD"
           ]),
         do: {:ok, String.split(out, "\n", trim: true)}
  end

  defp revert(root, start, subject, author, apply?) do
    format = "--format=%H%x1f%(trailers:key=#{Author.origin_trailer()},valueonly)"

    with {:ok, out} <- Repository.git(root, ["log", format, start <> "..HEAD"]) do
      shas =
        for line <- String.split(out, "\n", trim: true),
            [sha, origin] = String.split(line <> "\x1f", "\x1f") |> Enum.take(2),
            String.trim(origin) != "person",
            do: sha

      apply_reverts(root, shas, subject, author, apply?)
    end
  end

  defp apply_reverts(root, [], _subject, _author, _apply?) do
    with {:ok, head} <- Read.head(root), do: {:ok, %{commit: head, reverted: 0}}
  end

  defp apply_reverts(root, shas, subject, author, apply?) do
    case Repository.git(root, ["revert", "--no-commit" | shas]) do
      {:ok, _} when apply? ->
        with {:ok, _} <- Repository.git(root, commit_args(subject, author) ++ ["--allow-empty"]),
             {:ok, head} <- Read.head(root),
             do: {:ok, %{commit: head, reverted: length(shas)}}

      {:ok, _} ->
        Repository.git(root, ["revert", "--quit"])

        with {:ok, _} <- Repository.git(root, ["reset", "--hard", "--quiet", "HEAD"]),
             {:ok, head} <- Read.head(root),
             do: {:ok, %{commit: head, reverted: length(shas)}}

      {:error, _conflict} ->
        {:ok, paths} = Repository.git(root, ["diff", "--name-only", "--diff-filter=U"])
        Repository.git(root, ["revert", "--abort"])
        {:error, {:conflict, String.split(paths, "\n", trim: true)}}
    end
  end

  @doc """
  Who the platform is when it commits on nobody's behalf -- the baseline
  `ensure/1` writes, and later the generated side of a materialization.
  """
  @spec platform_author() :: Repository.author()
  def platform_author, do: Author.platform()

  defp initialize(root) do
    author = platform_author()
    baseline = commit_args("Workspace baseline", author) ++ ["--allow-empty"]

    with {:ok, _} <- Repository.git(root, ["init", "--initial-branch", @initial_branch]),
         :ok <- write_absent(Path.join(root, ".gitignore"), @project_gitignore),
         {:ok, _} <- Repository.git(root, ["add", "--all", "."]),
         {:ok, _} <- Repository.git(root, baseline) do
      {:ok, root}
    end
  end

  # `.gitignore` is the project's file, written once at `initialize/1` and
  # never over a builder's own. `.git/info/exclude` is the platform's, written
  # on every `ensure/1`, and is never committed.
  #
  # ⚠️ Only the renders and the scaffold report are excluded, never `.lagrange/` whole:
  # the design materializer commits a deletion there, and an
  # ignored file has no deletion to commit.
  defp write_platform_exclude(root) do
    exclude = Path.join(root, ".git/info/exclude")

    with :ok <- File.mkdir_p(Path.dirname(exclude)) do
      write_file(exclude, @platform_exclude)
    end
  end

  defp write_absent(path, contents) do
    if File.exists?(path), do: :ok, else: write_file(path, contents)
  end

  # ⚠️ Callers pass only the confined root joined to a literal;
  # `SOBELOW-SKIPS.md` row 25 rests on it. Never pass an outside path.
  defp write_file(path, contents) do
    case File.write(path, contents) do
      :ok -> :ok
      {:error, reason} -> {:error, {:ignore_rules_unwritable, path, reason}}
    end
  end

  # ⚠️ `--show-prefix` is empty exactly at a work tree's top, a linked worktree
  # included. A path comparison with `--show-toplevel` breaks on symlinks such
  # as macOS `/tmp`.
  defp repository?(root) do
    case Repository.git(root, ["rev-parse", "--show-prefix"]) do
      {:ok, output} -> String.trim(output) == ""
      {:error, _} -> false
    end
  end

  defp commit_args(message, %Author{} = author) do
    Repository.identity(author) ++
      ["commit", "--message", Author.message_with_trailers(author, message)]
  end
end
