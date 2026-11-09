defmodule Lagrange.Storage.Repository do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The one place in the platform that runs `git`.

  A workspace is a git repository, and this module is the named set of
  invocations that make it one. It is deliberately **not** an abstraction over
  version control: a second backend would need a second merge algorithm, and the
  merge is the only part of this that matters.

  ## What is here

  The availability check, `ensure/1` and `commit/3`, the
  off-tree materialization build `build/4`, and the one step that
  lands it, `merge/2`. Publishing adds three:
  `fetch_commit/3` moves one commit between two workspaces under the same
  tenant root, `publish_ref/3` lands it as the target's tree, and
  `count_since/2` counts a workspace's commits since a published one.

  ## Every invocation runs with the host's git configuration switched off

  `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM` are pinned to `/dev/null` and
  `GIT_CONFIG_NOSYSTEM` is set, so a `core.hooksPath`, a `merge.ours.driver` or
  an `init.defaultBranch` in the operator's `~/.gitconfig` cannot change what
  the platform does to a builder's workspace. `GIT_DIR`, `GIT_WORK_TREE` and
  `GIT_INDEX_FILE` are unset for the same reason: the repository this module
  acts on is the one named by `cd:`, never one the parent process was pointing
  at.

  Identity is passed per invocation as `-c user.name=… -c user.email=…` and is
  never written into a repository's config, so a workspace holds no record
  of whoever committed to it last.

  ## And git runs only inside the configured storage root

  Every entry point resolves its root through `Lagrange.Storage.Confinement`
  against the configured root before a single argument reaches
  git. A host with no configured root gets `:storage_root_not_configured` --
  the same refusal `Filesystem.run_path/1` gives: a platform not told where
  tenant files live must not pick somewhere.

  ## The check runs at boot

  A workspace materialized without history cannot be merged into later, so a
  missing git is reported when the deployment starts.

  ## The remedy is resolved without `PATH`

  ⚠️ Git is missing precisely when `PATH` is untrustworthy, so `remedy/0`
  probes package managers at absolute locations and reads `/etc/os-release`.
  """
  @moduledoc tier: :public

  alias Lagrange.Storage.Author
  alias Lagrange.Storage.Confinement
  alias Lagrange.Storage.Filesystem
  alias Lagrange.Storage.Repository.Availability
  alias Lagrange.Storage.Repository.Merge
  alias Lagrange.Storage.Repository.Read
  alias Lagrange.Storage.Repository.Write

  @typedoc "The refusal `check_available/0` returns when this host has no git."
  @type unavailable :: {:git_unavailable, String.t()}

  @typedoc """
  Who a commit is by. There is no default anywhere in this module: an
  unattributed commit does not compile.

  An `Lagrange.Storage.Author`, not a name and an email, because the author line
  is only half of its form: the other half is the `Lagrange-Origin` trailer the
  product reads, and a bare pair cannot carry it. Every commit this module
  writes gets both.
  """
  @type author :: Author.t()

  @typedoc """
  A root git will not be run in: outside the configured storage root, or on a
  host that has not been told where tenant storage lives at all.
  """
  @type confinement :: Confinement.refusal() | :storage_root_not_configured

  @typedoc "A git invocation that ran and failed, carrying what it said."
  @type failure ::
          {:git_failed, %{args: [String.t()], status: integer(), output: String.t()}}

  @typedoc """
  One page of a file's history: the entries it holds, and whether the history
  continues past them. The cursor for the next page is the last entry's `id`.
  """
  @type page :: %{entries: [entry()], more: boolean()}

  @typedoc """
  One commit of a file's history.

  `origin` is `:unknown` for a commit carrying no `Lagrange-Origin` trailer,
  which is what a builder's own `git commit` inside the container looks like.
  `at` is the author date as git printed it, ISO 8601 with the offset it was
  made in.
  """
  @type entry :: %{
          id: String.t(),
          subject: String.t(),
          name: String.t(),
          email: String.t(),
          at: String.t(),
          origin: Author.origin() | :unknown,
          run_id: String.t() | nil
        }

  @typedoc """
  A run of consecutive lines a person owns, both bounds inclusive and 1-based.
  """
  @type line_range :: %{first: pos_integer(), last: pos_integer()}

  @typedoc "A workspace whose ignore rules could not be written."
  @type ignore_rules :: {:ignore_rules_unwritable, String.t(), File.posix()}

  # ⚠️ Not a convenience. See the moduledoc: this is the whole of the platform's
  # protection against a host git configuration reaching a builder's workspace.
  @confining_env [
    {"GIT_CONFIG_GLOBAL", "/dev/null"},
    {"GIT_CONFIG_SYSTEM", "/dev/null"},
    {"GIT_CONFIG_NOSYSTEM", "1"},
    {"GIT_TERMINAL_PROMPT", "0"},
    # git's messages are read by the code (`Session`'s denied-path rule), so they stay English
    # whatever locale the host runs in.
    {"LC_ALL", "C"},
    {"LANGUAGE", nil},
    {"GIT_DIR", nil},
    {"GIT_WORK_TREE", nil},
    {"GIT_INDEX_FILE", nil}
  ]

  # ⚠️ `GIT_DIR` is set, not discovered: a workspace with a broken repository
  # would otherwise read from an enclosing checkout, which must be told apart
  # from a failure.
  @doc false
  def pinned(root), do: [{"GIT_DIR", Path.join(root, ".git")}]

  @doc false
  def present(root, sha) do
    case rev_parse(root, sha, pinned(root)) do
      {:ok, _} -> :ok
      {:error, _} -> {:error, {:commit_not_found, sha}}
    end
  end

  # ⚠️ Refused before git: a positional value beginning with `-` is an option
  # to `fetch`, `update-ref` and `rev-list`, and `--` does not guard all three.
  @doc false
  def commit_id(sha) do
    if Regex.match?(~r/\A[0-9a-f]{4,40}\z/, sha) do
      :ok
    else
      {:error, {:not_a_commit_id, sha}}
    end
  end

  @doc false
  def rev_parse(root, ref, env \\ []) do
    with {:ok, output} <-
           git(root, ["rev-parse", "--verify", "--quiet", ref <> "^{commit}"], env) do
      {:ok, String.trim(output)}
    end
  end

  # `diff --cached --quiet` answers through its exit status: 0 for an index
  # equal to `HEAD`, 1 for anything staged. Any other status is git failing
  # rather than answering, and is passed on as a failure rather than read as
  # "nothing to commit".
  @doc false
  def staged(root) do
    case git(root, ["diff", "--cached", "--quiet"]) do
      {:ok, _output} -> {:error, :nothing_to_commit}
      {:error, {:git_failed, %{status: 1}}} -> :ok
      {:error, _} = failure -> failure
    end
  end

  # Per invocation, never into a repository config. `GIT_CONFIG_GLOBAL` and
  # `GIT_CONFIG_SYSTEM` are already pinned to nothing, so a per-repo config
  # would be the one place a stale identity could survive a rename.
  @doc false
  def identity(%Author{} = author) do
    ["-c", "user.name=" <> author.name, "-c", "user.email=" <> author.email]
  end

  # ⚠️ Confinement runs with `Confinement.check_all/2` before every entry
  # point: the root is an absolute path the platform composed, which
  # `check/2` refuses.
  @doc false
  def directory(root) do
    with {:ok, storage_root} <- storage_root(),
         expanded = Path.expand(root),
         :ok <- Confinement.check_all(storage_root, [expanded]),
         true <- File.dir?(expanded) do
      {:ok, expanded}
    else
      false -> {:error, {:not_a_directory, Path.expand(root)}}
      {:error, _} = error -> error
    end
  end

  defp storage_root do
    case Filesystem.root() do
      nil -> {:error, :storage_root_not_configured}
      root -> {:ok, root}
    end
  end

  # ⚠️ An override replaces its `@confining_env` entry rather than being
  # appended: `System.cmd/3` does not define which duplicate wins.
  @doc false
  def git(root, args, env \\ []) do
    environment =
      Enum.reduce(@confining_env ++ env, Lagrange.Env.child(), fn {name, value}, acc ->
        List.keystore(acc, name, 0, {name, value})
      end)

    case System.cmd("git", args, cd: root, env: environment, stderr_to_stdout: true) do
      {output, 0} -> {:ok, output}
      {output, status} -> {:error, {:git_failed, %{args: args, status: status, output: output}}}
    end
  end

  # Availability
  defdelegate available?(), to: Availability
  defdelegate check_available(), to: Availability
  defdelegate remedy(), to: Availability
  defdelegate generic_remedy(), to: Availability

  # Reads
  defdelegate status(root), to: Read
  defdelegate status(root, paths), to: Read
  defdelegate added_by(root, subject, path), to: Read
  defdelegate files_at(root, subject, path), to: Read
  defdelegate head(root), to: Read
  defdelegate tree(root, rev \\ "HEAD"), to: Read
  defdelegate changed_since(root, sha, to \\ "HEAD"), to: Read
  defdelegate log(root, path), to: Read
  defdelegate log(root, path, opts), to: Read
  defdelegate person_ranges(root, path), to: Read
  defdelegate person_paths(root), to: Read
  defdelegate show(root, id, path), to: Read

  # Writes
  defdelegate ensure(root), to: Write
  defdelegate commit(root, message, author), to: Write
  defdelegate fetch_commit(root, source, sha), to: Write
  defdelegate publish_ref(root, ref, sha), to: Write
  defdelegate checkout_slot(root, slot, sha), to: Write
  defdelegate count_since(root, sha), to: Write
  defdelegate platform_author(), to: Write
  defdelegate keep(root, ref), to: Write
  defdelegate revert_since(root, start, subject, author, opts \\ []), to: Write

  # The generated line and merging it
  defdelegate materialized?(root), to: Merge
  defdelegate merge(root, author), to: Merge
  defdelegate merging?(root), to: Merge
  defdelegate conflicts(root), to: Merge
  defdelegate build(root, files, message, author), to: Merge
end
