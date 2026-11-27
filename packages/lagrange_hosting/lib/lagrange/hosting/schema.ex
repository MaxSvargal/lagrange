defmodule Lagrange.Hosting.Schema do
  @moduledoc """
  What the platform does against the live database of a hosted application
  (`sandbox/FR-001`): running a named command in its sandbox, the migrations
  it holds, undoing exactly what one run applied, and the prebuilt dependency
  set a fresh workspace starts from.

  A hosted application is always an `lagrange_gen` application, so these are the
  platform's facts about what it hosts. The sequence that generates a backend
  (the product's generation) calls them.
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.Credentials
  alias Lagrange.Hosting.MixCommand
  alias Lagrange.Hosting.Script

  @migrations "priv/repo/migrations"

  # A cold `mix deps.get` plus an Ash compile is the long pole, measured in
  # minutes rather than seconds on a first run.
  @timeout 900_000

  @standing "the materialized front end is unaffected and still serves its pages."

  @inspector_flag :studio_inspector

  @type failure :: {atom(), String.t()} | term()

  @doc """
  The config key `config/dev.exs` sets and the root layout reads.

  The guard is a runtime read rather than a generation-time branch because
  one file set serves every environment: `file_set/3` cannot know which
  build its output is compiled for.
  """
  @spec inspector_flag() :: atom()
  def inspector_flag, do: @inspector_flag

  @doc "Where generated migrations land, relative to the workspace."
  @spec migrations_path() :: String.t()
  def migrations_path, do: @migrations

  @doc """
  The migration files a workspace holds.

  Public so a test can assert this list is empty after a refused generation.
  """
  @spec migrations(String.t()) :: [String.t()]
  def migrations(workspace) do
    case File.ls(Path.join(workspace, @migrations)) do
      {:ok, files} -> files |> Enum.filter(&String.ends_with?(&1, ".exs")) |> Enum.sort()
      {:error, _none} -> []
    end
  end

  @doc """
  Gives each migration whose version an older file already holds the next free
  second, so two codegens in one second still migrate. Returns the
  `{from, to}` file names it renamed.
  """
  @spec separate_versions(String.t()) :: [{String.t(), String.t()}]
  def separate_versions(workspace) do
    dir = Path.join(workspace, @migrations)

    files =
      workspace
      |> migrations()
      |> Enum.filter(&(version(&1) =~ ~r/^\d+$/))
      |> Enum.sort_by(&{version(&1), mtime(dir, &1), &1})

    {renames, _taken, _seen} =
      Enum.reduce(files, {[], MapSet.new(files, &version/1), MapSet.new()}, fn
        file, {renames, taken, seen} ->
          v = version(file)

          if MapSet.member?(seen, v) do
            free = next_free(v, taken)
            to = free <> String.replace_prefix(file, v, "")
            File.rename!(Path.join(dir, file), Path.join(dir, to))
            {[{file, to} | renames], MapSet.put(taken, free), seen}
          else
            {renames, taken, MapSet.put(seen, v)}
          end
      end)

    Enum.reverse(renames)
  end

  defp version(file), do: file |> String.split("_", parts: 2) |> hd()

  defp mtime(dir, file) do
    case File.stat(Path.join(dir, file), time: :posix) do
      {:ok, %{mtime: mtime}} -> mtime
      {:error, _gone} -> 0
    end
  end

  defp next_free(version, taken) do
    next = later(version)
    if MapSet.member?(taken, next), do: next_free(next, taken), else: next
  end

  defp later(
         <<y::binary-4, mo::binary-2, d::binary-2, h::binary-2, mi::binary-2, s::binary-2>> = v
       ) do
    case NaiveDateTime.from_iso8601("#{y}-#{mo}-#{d}T#{h}:#{mi}:#{s}") do
      {:ok, at} -> at |> NaiveDateTime.add(1) |> Calendar.strftime("%Y%m%d%H%M%S")
      {:error, _} -> Integer.to_string(String.to_integer(v) + 1)
    end
  end

  defp later(v), do: Integer.to_string(String.to_integer(v) + 1)

  # Where the Docker image bakes the `prewarm/2` set. A Beam host builds it at
  # the path the product's `config/runtime.exs` passes here.
  #
  # ⚠️ The step succeeds on an image with no bake; it fails only when
  # `Lagrange.Hosting.execute_in_sandbox/3` cannot run a command at all.
  #
  # ⚠️ **Whole dependencies, never a file-by-file merge.** A refresh deletes
  # a dependency's `.mix/compile.elixir_scm`; merging the prebuilt one in
  # beside the workspace's older `ebin` makes Mix trust a build that does
  # not match the lock, and it stops on the version instead of rebuilding.
  # A workspace merged that way by an older boot loses that manifest here.
  # `cp -a` keeps the mtimes Mix compares, and the image bakes at
  # `/workspace` because Mix records absolute paths. `cp -a` run as root, as
  # on a rootless engine, also keeps the image user's owner, a subordinate
  # uid on the host, so the copy is handed to the user that made it.
  #
  # `@timeout` stays high: lowered, it fails every slow generation.
  @prewarm "/opt/prewarm"

  @complete ".complete"

  @doc """
  Where the sandbox sees the prebuilt `mix.lock`, `deps` and `_build`.
  """
  @spec prewarm_dir() :: String.t()
  def prewarm_dir do
    :lagrange_hosting
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:prewarm_dir, @prewarm)
  end

  # ⚠️ **Public, and tested on its own.** The image runs as a non-root `USER`,
  # and this step writes into `/workspace` before `mix` does; through `run/2`
  # the test would need a database and codegen to check a `cp`.
  @doc """
  Copies the image's baked `deps` and `_build` into the running sandbox's
  workspace, and reports what a failure to do so said.

  Always `:ok` for an image that carries no bake -- see the comment above.
  """
  @spec prewarm(struct(), keyword()) :: :ok | {:error, failure()}
  def prewarm(record, opts \\ []) do
    step(record, prewarm_command() <> "; exit 0", :prewarm, opts)
  end

  @doc """
  The copy `prewarm/2` runs, into the current directory. A server started
  before it compiles every dependency cold and holds the build lock the whole
  time, so `Lagrange.Hosting.MaterializedApp`'s start scripts run it first.
  """
  @spec prewarm_command() :: String.t()
  def prewarm_command do
    dir = prewarm_dir()
    vsn = ~S{grep -o 'vsn, *"[^"]*"'}

    "if [ -d #{dir}/deps ] && [ -f #{dir}/#{@complete} ] && " <>
      "[ \"$(cksum 2>/dev/null <#{dir}/mix.lock)\" = \"$(cat #{dir}/#{@complete})\" ] && " <>
      "{ [ ! -f mix.lock ] || cmp -s mix.lock #{dir}/mix.lock; }; then " <>
      "cp -n #{dir}/mix.lock . 2>/dev/null; " <>
      "mkdir -p deps _build; " <>
      "for f in #{dir}/deps/* #{dir}/_build/*/lib/*; do t=${f#\"#{dir}/\"}; " <>
      "[ -e \"$t\" ] || { mkdir -p \"${t%/*}\" && rm -rf \"$t.prewarm\" && " <>
      "cp -a \"$f\" \"$t.prewarm\" && chown -R -h \"$(id -u):$(id -g)\" \"$t.prewarm\" && " <>
      "mv \"$t.prewarm\" \"$t\"; } 2>/dev/null; done; " <>
      "for m in _build/*/lib/*/.mix/compile.elixir_scm; do l=${m%/.mix/*}; " <>
      "a=$l/ebin/${l##*/}.app; cmp -s \"$m\" \"#{dir}/$m\" && " <>
      "[ \"$(#{vsn} \"$a\" 2>/dev/null)\" != \"$(#{vsn} \"#{dir}/$a\" 2>/dev/null)\" ] && " <>
      "rm -f \"$m\" || :; done; " <>
      "else echo \"lagrange: the prebuilt set at #{dir} is missing, has no #{@complete} matching its mix.lock, " <>
      "or was built for another mix.lock than the workspace's, so it is not copied\" >&2; fi"
  end

  @doc """
  Undoes exactly the migrations one run applied, and annotates the failure.

  Public because a publish that fails after migrating has the same problem and
  must solve it the same way. The ⚠️ above is the
  reason a second implementation is not acceptable: the difference between
  `--step` and `--all` here is the difference between tidying up after a failed
  publish and dropping the tenant's data.
  """
  @spec rollback(struct(), struct(), [integer()], term(), keyword()) :: {:error, term()}
  def rollback(record, credential, before, {:migrate, message}, opts) do
    {applied, rolled_back} = unwind(record, credential, before, opts)

    {:error, {:migrate, message <> rollback_note(applied, rolled_back)}}
  end

  def rollback(_record, _credential, _before, reason, _opts), do: {:error, reason}

  # The schema changes a failed migration made are rolled
  # back, and the front end keeps serving -- which it does because the pages
  # read through a rescue that answers `[]` rather than raising when a table is
  # not there.
  #
  # ⚠️ **Exactly the versions this run applied, never `--all`.** Ecto rolls
  # back the failed migration itself; `--all` would also drop tables an
  # earlier successful run made, with the tenant's data in them.
  @doc """
  Rolls back exactly the migrations applied since `before`, and says how it went.

  `{applied, outcome}` — the versions this run added, and `:nothing_to_undo`,
  `:ok`, or `{:error, {:rollback, output}}`.

  Public because a failed publish has the same problem. `rollback/5` is this
  function plus the sentence it writes into a failure message; a publish
  needs the outcome itself to tell a rollback that worked from one that did
  not, without parsing prose.
  """
  @spec unwind(struct(), struct(), [integer()], keyword()) ::
          {[integer()], :nothing_to_undo | :ok | {:error, {atom(), String.t()}}}
  def unwind(record, credential, before, opts) do
    applied = Credentials.applied_versions(credential) -- before

    outcome =
      case length(applied) do
        0 ->
          :nothing_to_undo

        steps ->
          # ⚠️ `ash_postgres.rollback`, not `ash.rollback`: the umbrella task
          # prompts and ignores `--step`; with no tty it reads EOF, rolls back
          # nothing and exits 0.
          step(record, "mix ash_postgres.rollback --step #{steps}", :rollback, opts)
      end

    {applied, outcome}
  end

  defp rollback_note([], _outcome),
    do: "\n\nThe failed migration was rolled back by its own transaction; " <> @standing

  defp rollback_note(applied, :ok),
    do:
      "\n\n#{length(applied)} migration(s) this run had already applied were " <>
        "rolled back; " <> @standing

  defp rollback_note(applied, {:error, {_step, output}}),
    do:
      "\n\n⚠️ #{length(applied)} migration(s) this run applied could NOT be " <>
        "rolled back:\n#{output}"

  defp rollback_note(_applied, other), do: "\n\n#{inspect(other)}"

  @doc """
  Runs one shell command in a sandbox with the app's environment, named.

  `env: :optional` sources the credential only when the workspace holds one.
  `dir:` is where it runs, `/workspace` unless a publish names its slot.

  Public so the publish phases run their commands through the same path: the
  same `Credentials.with_env/1` wrapping, the same exit-status handling, and the
  same 40-line tail on failure. A phase that shelled out on its own would differ
  in the environment it exported, which is how a build that works in preview
  fails in production for reasons nobody can read off the output.
  """
  @spec step(struct(), String.t(), atom(), keyword()) :: :ok | {:error, {atom(), String.t()}}
  def step(record, command, name, opts) do
    script_opts = [
      timeout: Keyword.get(opts, :timeout, @timeout),
      env: Keyword.get(opts, :env, :required),
      dir: Keyword.get(opts, :dir, "/workspace")
    ]

    case Script.run(record, MixCommand.command(command), script_opts) do
      {:ok, %{status: 0}} ->
        :ok

      {:ok, %{status: status, tail: tail}} ->
        {:error, {name, "`#{command}` exited #{status}:\n#{tail}"}}

      {:error, reason} ->
        {:error, {name, "`#{command}` could not be run: #{inspect(reason)}"}}
    end
  end
end
