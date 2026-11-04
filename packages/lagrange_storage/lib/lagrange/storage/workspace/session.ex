defmodule Lagrange.Storage.Workspace.Session do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  One process per workspace, and the only caller of `Lagrange.Storage.Repository`'s
  writing functions.

  ## What it is for

  Three writers touch a workspace: a materialization, a person's save, and the
  agent working inside the container. Git has one index and one `index.lock`,
  and the loser of a race for it does not get a retry -- it gets a corrupt
  index, or a `.git/index.lock` left behind that makes every later write fail
  until somebody deletes a file by hand. A `Registry`-addressed process per
  workspace, started on demand by whichever writer arrives first, turns that
  race into a queue.

  ⚠️ Serialization is the feature: a save arriving during a materialization
  waits, rather than landing in a half-written index.

  ## Its central operation

  `checkpoint/3`: if the working tree has anything uncommitted, commit it
  attributed to the author given, and answer `:unchanged` when it does not.
  Everything else here is the same function `Repository` already exposes, moved
  behind the one process that may call it -- the domain logic stays with the
  caller that owns it, and only the git invocation is serialized.

  ## Lifetime

  Started on demand and `:temporary`, like the host's workspace
  watchers. It stops itself after `#{div(60_000, 1000)}` idle
  seconds: it holds nothing a caller needs between calls, so an old session and
  a fresh one are indistinguishable, and a platform serving many workspaces
  should not keep a process per workspace it has finished with.

  ⚠️ The registry key is the expanded root, not an environment id: two ids
  for one path would race the same `index.lock`.
  """
  @moduledoc tier: :public

  use GenServer

  alias Lagrange.Storage.Repository

  @registry __MODULE__.Registry
  @supervisor __MODULE__.Supervisor

  # ⚠️ Not the five-second default: `build/4` or `merge/2` can exceed it, and a
  # caller that gave up leaves git running for the next caller to race.
  @call_timeout :timer.minutes(5)

  @idle_ms :timer.seconds(60)

  @checkpoint_message "Workspace checkpoint"

  # One retry, and then the failure is reported. A file the container rewrites
  # continuously would loop here forever, and *this file is being written right
  # now* is worth saying rather than spinning on.
  @capture_attempts 2

  @typedoc "Why a checkpoint could not read the workspace."
  @type inaccessible ::
          {:path_not_accessible, %{paths: [String.t()], remedy: String.t()}}

  @typedoc "What a checkpoint did."
  @type checkpoint ::
          {:ok, String.t()}
          | :unchanged
          | {:merge_in_progress, [String.t()]}
          | {:error, inaccessible() | {:checkpoint_failed, term()} | term()}

  @typedoc "What a person's save did."
  @type save ::
          {:ok, String.t()}
          | :unchanged
          | {:error,
             inaccessible()
             | {:file_not_written, String.t(), File.posix()}
             | {:save_failed, term()}
             | term()}

  # -- Public API -----------------------------------------------------------

  @doc """
  Commits whatever is uncommitted in `root`, attributed to `author`.

  `:unchanged` when the working tree is already clean, which is the ordinary
  answer: a checkpoint runs before every other operation, and most of the time
  there is nothing for it to do.

  `{:merge_in_progress, paths}` when the workspace is in the middle of a merge,
  in which case nothing is committed. See the ⚠️ on `do_checkpoint/4` below.

  `{:error, {:path_not_accessible, %{paths: paths, remedy: sentence}}}` when a
  path in the tree cannot be read by this process. See `remedy/1` below.

  Options:

    * `:message` -- the commit message, `"#{@checkpoint_message}"` by default.
  """
  @spec checkpoint(String.t(), Repository.author(), keyword()) :: checkpoint()
  def checkpoint(root, author, opts \\ []) do
    message = Keyword.get(opts, :message, @checkpoint_message)
    call(root, {:checkpoint, message, author})
  end

  @doc """
  Writes `source` to `path` in `root` and commits it as `author`, with
  whatever the container left uncommitted captured first.

  `path` is relative to the workspace root and has already crossed
  `Lagrange.Storage.Confinement` at the caller -- this function joins it to the
  root and writes it.

  Three git operations that have to be one: a checkpoint of the agent's work,
  the write, and the person's commit. Doing them from the caller with three
  `Session` calls would leave gaps a materialization or a watcher checkpoint
  can land in, and the person's commit would then carry the container's
  bytes under their name instead of the person's.

  `:unchanged` when the saved bytes are the bytes already committed. The file
  was written either way; there is simply nothing new for the history to say.

  Options:

    * `:message` -- the commit subject, `"Save <path>"` by default.
  """
  @spec save(String.t(), String.t(), binary(), Repository.author(), keyword()) :: save()
  def save(root, path, source, author, opts \\ [])
      when is_binary(root) and is_binary(path) and is_binary(source) do
    message = Keyword.get(opts, :message, "Save " <> path)
    call(root, {:save, path, source, author, message})
  end

  @doc "`Lagrange.Storage.Repository.ensure/1`, serialized on `root`."
  @spec ensure(String.t()) :: {:ok, String.t()} | {:error, term()}
  def ensure(root), do: call(root, :ensure)

  @doc "`Lagrange.Storage.Repository.commit/3`, serialized on `root`."
  @spec commit(String.t(), String.t(), Repository.author()) ::
          {:ok, String.t()} | {:error, term()}
  def commit(root, message, author), do: call(root, {:commit, message, author})

  @doc "`Lagrange.Storage.Repository.build/4`, serialized on `root`."
  @spec build(String.t(), %{optional(String.t()) => binary()}, String.t(), Repository.author()) ::
          {:ok, String.t()} | {:error, term()}
  def build(root, files, message, author), do: call(root, {:build, files, message, author})

  @doc "`Lagrange.Storage.Repository.merge/2`, serialized on `root`."
  @spec merge(String.t(), Repository.author()) ::
          {:ok, String.t()} | {:conflict, [String.t()]} | {:error, term()}
  def merge(root, author), do: call(root, {:merge, author})

  @doc """
  `Lagrange.Storage.Repository.fetch_commit/3`, serialized on `root` -- the
  **target** workspace, which is the one being written.

  New at the session level rather than called straight from the publish worker,
  for the reason the moduledoc gives: a fetch writes objects and takes git's
  lock in the target, and a publish runs while the platform's other writers --
  a materialization, a watcher checkpoint -- are free to arrive at the same
  workspace. `source` is only read, so it is not the key here; a publish out of
  a workspace somebody is committing to reads whatever that workspace's history
  holds at the moment git looks, which is what the pinned sha already names.
  """
  @spec fetch_commit(String.t(), String.t(), String.t()) ::
          {:ok, String.t()} | {:error, term()}
  def fetch_commit(root, source, sha), do: call(root, {:fetch_commit, source, sha})

  @doc """
  `Lagrange.Storage.Repository.publish_ref/3`, serialized on `root`.

  The step that makes the target workspace's tree the artifact's tree, and the
  one that changes what the environment serves.
  """
  @spec publish_ref(String.t(), String.t(), String.t()) ::
          {:ok, String.t()} | {:error, term()}
  def publish_ref(root, ref, sha), do: call(root, {:publish_ref, ref, sha})

  @doc """
  `Lagrange.Storage.Repository.checkout_slot/3`, serialized on `root`.

  The step that puts a candidate's tree in the slot it will run from, without
  touching the slot that serves.
  """
  @spec checkout_slot(String.t(), String.t(), String.t()) ::
          {:ok, String.t()} | {:error, term()}
  def checkout_slot(root, slot, sha), do: call(root, {:checkout_slot, slot, sha})

  @doc """
  Keeps the attempt under `ref` and answers its commit once the reverts since
  `start` are known to apply (`agents/FR-335`), serialized on `root`.
  """
  @spec keep(String.t(), String.t(), String.t(), String.t(), Repository.author()) ::
          {:ok, String.t()} | {:error, term()}
  def keep(root, ref, start, subject, author),
    do: call(root, {:keep, ref, start, subject, author})

  @doc "`Lagrange.Storage.Repository.revert_since/4`, serialized on `root`."
  @spec restore(String.t(), String.t(), String.t(), Repository.author()) ::
          {:ok, %{commit: String.t(), reverted: non_neg_integer()}} | {:error, term()}
  def restore(root, start, subject, author), do: call(root, {:restore, start, subject, author})

  @doc "The session for `root` on this node, or `nil`."
  @spec whereis(String.t()) :: pid() | nil
  def whereis(root) do
    case Registry.lookup(@registry, key(root)) do
      [{pid, _}] -> pid
      [] -> nil
    end
  end

  @doc false
  # ⚠️ `:temporary`: this exits `:normal` when idle, and a `:permanent` child
  # would be restarted, keeping a process per workspace forever.
  def child_spec(opts) do
    opts
    |> super()
    |> Map.put(:restart, :temporary)
  end

  @doc false
  def start_link(opts) do
    root = Keyword.fetch!(opts, :root)
    GenServer.start_link(__MODULE__, opts, name: via(root))
  end

  defp key(root), do: Path.expand(root)

  defp via(root), do: {:via, Registry, {@registry, key(root)}}

  # A session that is already stopping can win the `already_started` race and
  # be gone by the time the call lands. One retry is enough: the second
  # `start_child` cannot find the dead registration.
  defp call(root, request, retry? \\ true) do
    with {:ok, pid} <- ensure_started(root) do
      GenServer.call(pid, request, @call_timeout)
    end
  catch
    :exit, _reason when retry? -> call(root, request, false)
    :exit, reason -> {:error, {:session_unavailable, reason}}
  end

  defp ensure_started(root) do
    case DynamicSupervisor.start_child(
           @supervisor,
           {__MODULE__, root: key(root), callers: Lagrange.Owner.carry()}
         ) do
      {:ok, pid} -> {:ok, pid}
      {:error, {:already_started, pid}} -> {:ok, pid}
      {:error, reason} -> {:error, {:session_unavailable, reason}}
    end
  end

  # -- Server ---------------------------------------------------------------

  @impl GenServer
  def init(opts) do
    Lagrange.Owner.adopt(Keyword.get(opts, :callers, []))
    {:ok, %{root: Keyword.fetch!(opts, :root)}, @idle_ms}
  end

  @impl GenServer
  def handle_call({:checkpoint, message, author}, _from, state) do
    {:reply, do_checkpoint(state.root, message, author), state, @idle_ms}
  end

  def handle_call({:save, path, source, author, message}, _from, state) do
    {:reply, do_save(state.root, path, source, author, message), state, @idle_ms}
  end

  def handle_call(:ensure, _from, state) do
    {:reply, Repository.ensure(state.root), state, @idle_ms}
  end

  def handle_call({:commit, message, author}, _from, state) do
    {:reply, Repository.commit(state.root, message, author), state, @idle_ms}
  end

  def handle_call({:build, files, message, author}, _from, state) do
    {:reply, Repository.build(state.root, files, message, author), state, @idle_ms}
  end

  def handle_call({:merge, author}, _from, state) do
    {:reply, Repository.merge(state.root, author), state, @idle_ms}
  end

  def handle_call({:fetch_commit, source, sha}, _from, state) do
    {:reply, Repository.fetch_commit(state.root, source, sha), state, @idle_ms}
  end

  def handle_call({:publish_ref, ref, sha}, _from, state) do
    {:reply, Repository.publish_ref(state.root, ref, sha), state, @idle_ms}
  end

  def handle_call({:keep, ref, start, subject, author}, _from, state) do
    reply =
      with :ok <- captured(do_checkpoint(state.root, "Checkpoint", author)),
           {:ok, kept} <- Repository.keep(state.root, ref),
           {:ok, _tried} <-
             Repository.revert_since(state.root, start, subject, author, apply?: false),
           do: {:ok, kept}

    {:reply, reply, state, @idle_ms}
  end

  def handle_call({:restore, start, subject, author}, _from, state) do
    {:reply, Repository.revert_since(state.root, start, subject, author), state, @idle_ms}
  end

  def handle_call({:checkout_slot, slot, sha}, _from, state) do
    {:reply, Repository.checkout_slot(state.root, slot, sha), state, @idle_ms}
  end

  defp captured({:ok, _commit}), do: :ok
  defp captured(:unchanged), do: :ok
  defp captured(other), do: {:error, other}

  @impl GenServer
  def handle_info(:timeout, state), do: {:stop, :normal, state}

  # ⚠️ A checkpoint inside a merge commits nothing: any commit there concludes
  # the merge, recording the conflict markers as its resolution.
  #
  # The state is named rather than `:unchanged`, since the tree is not clean.
  # Only a person's save, through `commit/3`, concludes a merge.
  defp do_checkpoint(root, message, author, attempts_left \\ @capture_attempts) do
    if Repository.merging?(root) do
      {:merge_in_progress, Repository.conflicts(root)}
    else
      commit_checkpoint(root, message, author, attempts_left)
    end
  end

  defp commit_checkpoint(root, message, author, attempts_left) do
    case Repository.commit(root, message, author) do
      {:ok, sha} ->
        {:ok, sha}

      {:error, :nothing_to_commit} ->
        :unchanged

      {:error, reason} ->
        cond do
          attempts_left > 1 and mid_write?(reason) ->
            commit_checkpoint(root, message, author, attempts_left - 1)

          paths = inaccessible(reason) ->
            {:error, {:path_not_accessible, %{paths: paths, remedy: remedy(paths)}}}

          true ->
            {:error, {:checkpoint_failed, reason}}
        end
    end
  end

  # ⚠️ The container's bytes are checkpointed first, so the commit shown as
  # the person's edit holds only the saved file.
  #
  # `{:merge_in_progress, _}` is not a refusal here: a person saving the file
  # resolves the conflict. The watcher and the materializer refuse.
  defp do_save(root, path, source, author, message) do
    with :ok <- capture_prior_work(root),
         :ok <- put(root, path, source) do
      case Repository.commit(root, message, author) do
        {:ok, sha} -> {:ok, sha}
        {:error, :nothing_to_commit} -> :unchanged
        {:error, reason} -> {:error, {:save_failed, reason}}
      end
    end
  end

  defp capture_prior_work(root) do
    case do_checkpoint(root, @checkpoint_message, Repository.platform_author()) do
      {:ok, _sha} -> :ok
      :unchanged -> :ok
      {:merge_in_progress, _paths} -> :ok
      {:error, _reason} = refused -> refused
    end
  end

  # Parent directories are created for a save into a new directory.
  #
  # ⚠️ Whether the path may be written is decided before the call, by
  # `Lagrange.Storage.Confinement` and the caller's own workspace rules, never here.
  defp put(root, path, source) do
    absolute = Path.join(root, path)

    with :ok <- File.mkdir_p(Path.dirname(absolute)),
         :ok <- File.write(absolute, source) do
      :ok
    else
      {:error, reason} -> {:error, {:file_not_written, path, reason}}
    end
  end

  # ⚠️ A file the container wrote as another uid makes `git add --all .` fail
  # with status 128 and names nothing a person can act on.
  #
  # So the paths are lifted out of git's output and a remedy is stated; a
  # workspace can hold such a file whatever uid the container runs as.
  @path_denied ~r/^error: (?:open\("(?<open>[^"]+)"\)|cannot opendir '(?<dir>[^']+)'|unable to index file '(?<index>[^']+)').*Permission denied/m

  defp inaccessible({:git_failed, %{output: output}}) do
    case Regex.scan(@path_denied, output, capture: :all_names) do
      [] -> nil
      matches -> matches |> List.flatten() |> Enum.reject(&(&1 == "")) |> Enum.uniq()
    end
  end

  defp inaccessible(_reason), do: nil

  # ⚠️ The uid is read at failure time: in a release it is whatever the
  # operator started the process as, not a configured value.
  defp remedy(paths) do
    uid = uid()

    "the platform process runs as uid #{uid} and cannot read " <>
      "#{Enum.join(paths, ", ")}. Give it back with " <>
      "`chown -R #{uid} <workspace>` from a shell that can, or rebuild the " <>
      "sandbox image so the container writes as that uid (design.md D13)."
  end

  # A host without `id` (see `Lagrange.Host`) still gets a usable sentence: the
  # paths are the half of the remedy that names the problem, and the uid is the
  # half that explains it.
  defp uid do
    case Lagrange.Host.uid() do
      {:ok, uid} -> uid
      :error -> "the one it was started with"
    end
  end

  # ⚠️ The container's writes are not serialized, so `git add --all .` can
  # read a file mid-write and fail with *short read while indexing*.
  #
  # That is a capture taken early, not a failure: it is retried, and the next
  # checkpoint commits the rest.
  defp mid_write?({:git_failed, %{output: output}}) do
    String.contains?(output, "short read while indexing") or
      String.contains?(output, "failed to insert into database")
  end

  defp mid_write?(_reason), do: false
end
