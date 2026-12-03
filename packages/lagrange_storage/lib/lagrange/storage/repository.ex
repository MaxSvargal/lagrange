defmodule Lagrange.Storage.Repository do
  use Lagrange.Boundary,
    top_level?: true,
    deps: [Lagrange.Storage.Author, Lagrange.Storage.Backend, Lagrange.Storage.Confinement],
    dirty_xrefs: [Lagrange.Storage.Filesystem]

  @moduledoc """
  The one place in the platform that runs `git`.

  The availability check, `ensure/1` and `commit/3`, the off-tree
  materialization build `build/4`, and `merge/2`, which lands it. Publishing:
  `fetch_commit/3` moves one commit between two workspaces of one tenant root,
  `publish_ref/3` lands it as the target's tree, and `count_since/2` counts a
  workspace's commits since a published one.

  ⚠️ Every invocation runs with the host's git configuration off:
  `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM` are pinned to `/dev/null`,
  `GIT_CONFIG_NOSYSTEM` is set, and `GIT_DIR`, `GIT_WORK_TREE` and
  `GIT_INDEX_FILE` are unset. Identity is passed per invocation as `-c`.

  Every entry point resolves its root through `Lagrange.Storage.Confinement`
  before an argument reaches git; with no configured root it answers
  `:storage_root_not_configured`. A missing git is reported at boot, and
  `remedy/0` probes package managers at absolute paths, never through `PATH`.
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
    # ⚠️ `Session` reads git's messages, so they stay English in any host locale.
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

  @doc false
  def staged(root) do
    case git(root, ["diff", "--cached", "--quiet"]) do
      {:ok, _output} -> {:error, :nothing_to_commit}
      {:error, {:git_failed, %{status: 1}}} -> :ok
      {:error, _} = failure -> failure
    end
  end

  # ⚠️ Per invocation, never into a repository config, where a stale identity
  # would survive a rename.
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
         true <- Lagrange.Storage.Backend.dir?(expanded) do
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

  # The workspace's home runs it (`sandbox/FR-1559`): `run_git/3` here or on its gateway.
  @doc false
  def git(root, args, env \\ []) do
    case Lagrange.Storage.Backend.git(root, args, @confining_env ++ env) do
      {output, 0} -> {:ok, output}
      {:error, _reason} = error -> error
      {output, status} -> {:error, {:git_failed, %{args: args, status: status, output: output}}}
    end
  end

  # ⚠️ An override replaces its `@confining_env` entry rather than being
  # appended: `System.cmd/3` does not define which duplicate wins.
  @doc false
  def run_git(root, args, env) do
    environment =
      Enum.reduce(env, Lagrange.Env.child(), fn {name, value}, acc ->
        List.keystore(acc, name, 0, {name, value})
      end)

    System.cmd("git", args, cd: root, env: environment, stderr_to_stdout: true)
  end

  defdelegate available?(), to: Availability
  defdelegate check_available(), to: Availability
  defdelegate remedy(), to: Availability
  defdelegate generic_remedy(), to: Availability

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

  defdelegate ensure(root), to: Write
  defdelegate commit(root, message, author), to: Write
  defdelegate fetch_commit(root, source, sha), to: Write
  defdelegate publish_ref(root, ref, sha), to: Write
  defdelegate checkout_slot(root, slot, sha), to: Write
  defdelegate count_since(root, sha), to: Write
  defdelegate platform_author(), to: Write
  defdelegate keep(root, ref), to: Write
  defdelegate revert_since(root, start, subject, author, opts \\ []), to: Write

  defdelegate materialized?(root), to: Merge
  defdelegate merge(root, author), to: Merge
  defdelegate merging?(root), to: Merge
  defdelegate conflicts(root), to: Merge
  defdelegate build(root, files, message, author), to: Merge
end
