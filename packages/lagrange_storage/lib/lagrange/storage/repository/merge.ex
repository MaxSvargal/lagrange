defmodule Lagrange.Storage.Repository.Merge do
  @moduledoc """
  The materialization's own line of history and its way into the
  project's: building generated files into a commit on the generated ref,
  whether there is one, merging it, whether a merge is in progress, and the
  conflicts it left.

  The generated ref is named once, here, because these are the only functions
  that read it.

  Called through `Lagrange.Storage.Repository`, whose moduledoc states the rules
  every part keeps.
  """
  @moduledoc tier: :internal

  alias Lagrange.Storage.Author
  alias Lagrange.Storage.Backend
  alias Lagrange.Storage.Confinement
  alias Lagrange.Storage.Repository
  alias Lagrange.Storage.Repository.Availability
  alias Lagrange.Storage.Repository.Read

  @generated_ref "refs/lagrange/generated"

  # Read until the workspace's next build writes the ref above
  # (`deployment/FR-121`): an old release's line of history stays one line.
  @old_generated_ref "refs/axonn/generated"

  # ⚠️ Every scratch file of `build/4` goes here, under `.git`: a build leaves
  # the working tree byte-identical.
  @scratch ".git/lagrange-build"

  # ⚠️ Every generated entry is a regular non-executable file: the materializer
  # hands over contents, not modes. An executable generated file is a change to
  # whatever produces the file set, not to this.
  @generated_mode "100644"

  # ⚠️ Chunked: one `--cacheinfo` per entry on the command line, and hundreds of
  # files would reach `ARG_MAX`.
  @cacheinfo_per_call 200

  @doc """
  Whether this workspace holds a materialization -- whether
  `#{@generated_ref}` names a commit.

  ⚠️ Not *is the workspace empty*. A directory somebody wrote a file into by
  hand holds no materialization, and this says so; the ref exists only because
  `build/4` put it there.
  """
  @spec materialized?(String.t()) :: boolean()
  def materialized?(root) when is_binary(root) do
    case Repository.directory(root) do
      {:ok, expanded} -> materialized(expanded) == :ok
      {:error, _} -> false
    end
  end

  @doc """
  Merges the last `build/4` into the working branch. **The only call in this
  module that changes the working tree.**

  Returns the merge commit, or `{:conflict, paths}` with the conflict left in
  the tree for someone to resolve, or an error after the working tree has been
  put back exactly as it was.

  ## ⚠️ A conflict is not a failure, and is deliberately not aborted

  `git merge` leaves both versions in the file and the merge in progress,
  and `design/FR-177/S3` asks for exactly that: named, both sides readable, and
  neither discarded. The code view can already open a file with markers in it,
  so resolving is editing and saving. Aborting here instead would throw away
  the generated side and report success in doing it, and every automatic
  resolution rule discards somebody's work silently -- the sentence
  `design/FR-007/S3` exists against.

  Anything else -- a path the merge cannot write, an index it cannot lock --
  is put back before the failure is returned, so a caller never sees a
  half-applied tree.

  ## ⚠️ `git merge --abort` is not enough on its own, and the workspace must be clean

  A merge that dies inside the strategy -- `error: unable
  to create file locked/new.ex: Permission denied`, status 2 -- has already
  written some of the files it decided on and has **not** left a merge in
  progress, so `--abort` answers *there is no merge to abort* and the
  half-written tree stays. Recovering from that needs a `reset --hard`, and a
  `reset --hard` is only honest if there was nothing uncommitted to lose.

  So a dirty workspace is refused up front with `{:workspace_dirty, paths}`
  rather than merged into. That is the order a
  materialization keeps -- checkpoint, then merge -- stated as a precondition instead of a convention,
  and it is what makes *the workspace is exactly as it was* a fact rather than
  a hope.
  """
  @spec merge(String.t(), Repository.author()) ::
          {:ok, String.t()}
          | {:conflict, [String.t()]}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}
             | :nothing_materialized
             | {:workspace_dirty, [String.t()]}}
  def merge(root, %Author{} = author) when is_binary(root) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         :ok <- materialized(expanded),
         :ok <- clean(expanded) do
      case Repository.git(expanded, merge_args(author, generated_ref(expanded))) do
        {:ok, _} -> Read.head(expanded)
        {:error, failure} -> merge_failed(expanded, failure)
      end
    end
  end

  defp materialized(root) do
    case generated_ref(root) do
      nil -> {:error, :nothing_materialized}
      _ref -> :ok
    end
  end

  defp generated_ref(root) do
    Enum.find(
      [@generated_ref, @old_generated_ref],
      &match?({:ok, _sha}, Repository.rev_parse(root, &1))
    )
  end

  defp clean(root) do
    case Repository.git(root, ["status", "--porcelain", "-z"]) do
      {:ok, ""} -> :ok
      {:ok, output} -> {:error, {:workspace_dirty, String.split(output, "\0", trim: true)}}
      {:error, _} = error -> error
    end
  end

  defp merge_args(%Author{} = author, generated_ref) do
    Repository.identity(author) ++
      [
        "merge",
        # ⚠️ `--message`, not `--no-edit`: git's default merge subject carries
        # none of the platform's trailers.
        "--message",
        Author.message_with_trailers(author, "Merge #{generated_ref}"),
        # ⚠️ The generated line is its own root: the first merge into a
        # workspace has no common ancestor, and git refuses without this.
        "--allow-unrelated-histories",
        generated_ref
      ]
  end

  # ⚠️ The abort's result is discarded; the caller is told the merge's failure,
  # which names the cause. `Session` notices a workspace still holding a merge.
  defp merge_failed(root, failure) do
    case conflicted(root) do
      [] ->
        restore(root)
        {:error, failure}

      paths ->
        {:conflict, paths}
    end
  end

  # ⚠️ `--abort` first, for `ORIG_HEAD`; `reset` for what it cannot undo; `clean`
  # for the files the strategy left. No `-x`: deleting an ignored `_build` turns
  # a failed materialization into a full rebuild.
  defp restore(root) do
    _ = Repository.git(root, ["merge", "--abort"])

    case clean(root) do
      :ok ->
        :ok

      _ ->
        _ = Repository.git(root, ["reset", "--hard", "HEAD"])
        _ = Repository.git(root, ["clean", "-fdq"])
        :ok
    end
  end

  defp conflicted(root) do
    case Repository.git(root, ["diff", "--name-only", "--diff-filter=U", "-z"]) do
      {:ok, output} -> String.split(output, "\0", trim: true)
      {:error, _} -> []
    end
  end

  @doc """
  Whether `root` is in the middle of a merge -- whether `MERGE_HEAD` names a
  commit.

  ⚠️ Not *whether any file holds conflict markers*. A merge whose conflicts
  have all been staged still has `MERGE_HEAD`, and the next commit in it is a
  merge commit whoever staged them meant to make. The marker in the file is a
  symptom; this is the state.

  `Lagrange.Storage.Workspace.Session.checkpoint/3` asks it so that an automatic
  commit never concludes a merge on a person's behalf.
  """
  @spec merging?(String.t()) :: boolean()
  def merging?(root) when is_binary(root) do
    case Repository.directory(root) do
      {:ok, expanded} -> match?({:ok, _}, Repository.rev_parse(expanded, "MERGE_HEAD"))
      {:error, _} -> false
    end
  end

  @doc """
  The paths of `root` whose merge is unresolved, empty when none are.

  What `merge/2` names in its `{:conflict, paths}`, asked again by a caller
  that has one of these workspaces in front of it and wants to say which files
  the person still has to settle.
  """
  @spec conflicts(String.t()) :: [String.t()]
  def conflicts(root) when is_binary(root) do
    case Repository.directory(root) do
      {:ok, expanded} -> conflicted(expanded)
      {:error, _} -> []
    end
  end

  @doc """
  Builds `files` into a commit on `#{@generated_ref}` without touching the
  working tree, and returns the commit it wrote.

  `files` is a map of workspace-relative path to contents -- the whole
  generated set, not a delta. A path the previous build wrote and this one
  omits is absent from the new tree, which is how a materialization that stops
  generating a file gets to delete it when the next merge runs.

  ## ⚠️ Nothing here is observable in the working tree, and that is the design

  The contents are hashed into the object database (`hash-object -w`), the
  entries are assembled in a **temporary** `GIT_INDEX_FILE`, and `write-tree`,
  `commit-tree` and `update-ref` all work on objects. The repository's real
  index is never opened, so a builder with staged work in the workspace keeps
  it, and a failure at any step leaves both the tree and `#{@generated_ref}`
  where they were -- `design/FR-007/S1` by construction rather than by a
  restore path somebody has to keep correct.

  ## ⚠️ The first build is a root commit, and deliberately not parented on `HEAD`

  Parenting the first build on the repository's first commit cannot work. The
  merge base of `HEAD` and a commit descended from it **is** `HEAD`, so a
  generated tree holding only generated files reads as *the base had
  `existing/kept.txt` and the generated side removed it*, and the first
  materialization deletes every hand-written file in the workspace. The test
  case that guards it is named in `repository_merge_test.exs`.

  So `#{@generated_ref}` is its own line of history -- a root commit holding
  the generated set and nothing else, the shape cruft and copier use for a
  template branch. `merge/2` passes `--allow-unrelated-histories` for the first
  merge, answered where it arises. From the second build on the parent is the previous
  generated commit, and the base is real in the ordinary way.
  """
  @spec build(String.t(), %{optional(String.t()) => binary()}, String.t(), Repository.author()) ::
          {:ok, String.t()}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}
             | :nothing_to_build}
  def build(root, files, message, %Author{} = author)
      when is_binary(root) and is_map(files) and is_binary(message) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         :ok <- buildable(expanded, files),
         {:ok, parent} <- generated_parent(expanded) do
      scratch = Path.join(expanded, "#{@scratch}-#{System.unique_integer([:positive])}")
      :ok = Backend.mkdir_p(scratch)

      try do
        with {:ok, entries} <- hashed(expanded, scratch, files),
             {:ok, tree} <- written_tree(expanded, scratch, entries),
             {:ok, commit} <- commit_tree(expanded, tree, parent, message, author),
             {:ok, _} <- Repository.git(expanded, ["update-ref", @generated_ref, commit]) do
          {:ok, commit}
        end
      after
        Backend.rm_rf(scratch)
      end
    end
  end

  defp buildable(_root, files) when map_size(files) == 0, do: {:error, :nothing_to_build}

  defp buildable(root, files) do
    Confinement.check_all(root, Enum.map(Map.keys(files), &Path.expand(&1, root)))
  end

  defp generated_parent(root) do
    with ref when is_binary(ref) <- generated_ref(root),
         {:ok, sha} <- Repository.rev_parse(root, ref) do
      {:ok, [sha]}
    else
      _none -> {:ok, []}
    end
  end

  # ⚠️ Contents reach `hash-object` through a file, not `--stdin`:
  # `System.cmd/3` gives a command no stdin. Inside `.git` no `.gitattributes`
  # clean filter applies.
  defp hashed(root, scratch, files) do
    blob = Path.join(scratch, "blob")

    Enum.reduce_while(files, {:ok, []}, fn {path, contents}, {:ok, entries} ->
      :ok = Backend.write(blob, contents)

      case Repository.git(root, ["hash-object", "-w", "--", blob]) do
        {:ok, output} -> {:cont, {:ok, [{path, String.trim(output)} | entries]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp written_tree(root, scratch, entries) do
    index = Path.join(scratch, "index")
    env = [{"GIT_INDEX_FILE", index}]

    entries
    |> Enum.chunk_every(@cacheinfo_per_call)
    |> Enum.reduce_while(:ok, fn chunk, :ok ->
      args = ["update-index", "--add"] ++ Enum.flat_map(chunk, &cacheinfo/1)

      case Repository.git(root, args, env) do
        {:ok, _} -> {:cont, :ok}
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> case do
      :ok ->
        with {:ok, output} <- Repository.git(root, ["write-tree"], env),
             do: {:ok, String.trim(output)}

      {:error, _} = error ->
        error
    end
  end

  defp cacheinfo({path, sha}) do
    ["--cacheinfo", "#{@generated_mode},#{sha},#{path}"]
  end

  defp commit_tree(root, tree, parent, message, %Author{} = author) do
    args =
      Repository.identity(author) ++
        [
          "commit-tree",
          tree,
          "-m",
          Author.message_with_trailers(author, message)
        ] ++ Enum.flat_map(parent, &["-p", &1])

    with {:ok, output} <- Repository.git(root, args), do: {:ok, String.trim(output)}
  end
end
