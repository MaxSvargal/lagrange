defmodule Lagrange.Hosting.StartRepair do
  @moduledoc """
  What an application's start repairs on its own: the pending migrations
  after a live deployment (`sandbox/FR-316`) and a dependency whose build
  failed (`sandbox/FR-317`).
  """

  require Logger

  alias Lagrange.Hosting.MixCommand
  alias Lagrange.Hosting.OperationLog
  alias Lagrange.Hosting.SiteFacts
  alias Lagrange.Hosting.Slots

  @read_timeout_ms 10_000
  @migrate_seconds 300
  @detail_chars 4_000
  @note "_build/.lagrange-migrate-failed"
  @migrate_failed "lagrange: the pending migrations failed at the start; the server starts on the database as it is; status"
  @timed_out "lagrange: the pending migrations did not finish in #{@migrate_seconds} s"
  @unreadable "lagrange: the deployments could not be read, so the start does not run the pending migrations"
  @rebuilt "lagrange: removed the build of a dependency that failed to build, retrying once:"
  @migration_failed "migration_failed"

  @type mode :: boolean() | :unreadable

  @doc "Whether `record`'s start migrates: its environment's last deployment went live and none is under way."
  @spec migrate(struct()) :: mode()
  def migrate(%{environment_ref: env} = record) when is_binary(env) do
    Lagrange.Hosting.in_flight_deployments!([env], authorize?: false) == [] and
      match?(
        {:ok, %{state: :live}},
        Lagrange.Hosting.last_finished_deployment(env, authorize?: false)
      )
  rescue
    error ->
      Logger.warning("sandbox #{record.id}: #{@unreadable}: #{Exception.message(error)}")
      :unreadable
  end

  def migrate(_record), do: false

  @doc """
  The shell step that compiles and migrates before the server, one start at a
  time per `workspace`, in the mix environment of what the start serves:
  `env`, or the start's own for a source start. A compile that fails leaves the server to show its
  error; a migration that fails or outlasts #{@migrate_seconds} s leaves its
  output in `#{@note}`, and the server starts.
  """
  @spec migrated(mode(), String.t(), String.t() | nil) :: String.t()
  def migrated(mode, workspace, env \\ nil)
  def migrated(false, _workspace, _env), do: "rm -f #{@note}"
  def migrated(:unreadable, _workspace, _env), do: "rm -f #{@note}; echo \"#{@unreadable}\""

  def migrated(true, workspace, env) do
    migrate = in_env("mix ash.migrate", env)

    """
    rm -f #{@note}
    if #{healed(in_env("mix compile", env))}; then
      mkdir -p #{workspace}/_build
      {
        command -v flock >/dev/null 2>&1 && flock -w #{@migrate_seconds} 9
        t=; command -v timeout >/dev/null 2>&1 && t="timeout #{@migrate_seconds}"
        if $t sh -c #{shell_quote(migrate)} >#{@note}.run 2>&1; then
          rm -f #{@note}.run
        else
          s=$?
          [ "$s" -eq 124 ] && echo "#{@timed_out}" >>#{@note}.run
          mv #{@note}.run #{@note}; cat #{@note}; echo "#{@migrate_failed} $s"
        fi
      } 9>>#{workspace}/_build/.lagrange-migrate.lock
    fi
    """
  end

  @doc """
  `command` as a shell step that, when it fails naming a dependency in what
  it wrote to `$log` before the server booted, removes that dependency's
  builds and runs it once more.
  """
  @spec healed(String.t()) :: String.t()
  def healed(command) do
    booted = ~S{sed -e '/Endpoint at http/,$d' -e '/Running .*Endpoint with/,$d'}

    named =
      ~S{sed -n -e 's/.*[Cc]ould not compile dependency :\([a-z0-9_]*\).*/\1/p' } <>
        ~S{-e 's/.*could not find application file: \([a-z0-9_]*\)\.app.*/\1/p'}

    "{ h=$(($(wc -l <\"$log\") + 1)); #{command} || " <>
      "{ d=$(tail -n \"+$h\" \"$log\" | #{booted} | #{named} | head -n 1); " <>
      "[ -n \"$d\" ] && echo \"#{@rebuilt} $d\" && rm -rf _build/*/lib/\"$d\" && #{command}; }; }"
  end

  @doc false
  @spec read_command(Slots.serving()) :: String.t()
  def read_command(slot), do: "cd #{Slots.dir(slot)} && tail -c 65536 #{@note} && rm -f #{@note}"

  @doc false
  @spec detail(String.t()) :: String.t()
  def detail(output) do
    kept =
      output
      |> String.replace_invalid()
      |> String.replace(~r{(://[^:/@\s]+:)[^@\s]+@}, "\\1[REDACTED]@")
      |> String.replace(
        ~r/((?:password|passwd|secret|token|api_?key)["']?\s*[:=]\s*["']?)[^\s"',}]+/i,
        "\\1[REDACTED]"
      )
      |> String.slice(-@detail_chars, @detail_chars)

    @migration_failed <> "\n" <> kept
  end

  @doc """
  Writes a start record carrying `detail/1` when the migrations failed at the
  serving slot's last start, once; the application serves on the database as
  it was.
  """
  @spec record_migration_failure(struct()) :: :ok
  def record_migration_failure(record) do
    with true <- migrate(record),
         output when is_binary(output) <- migration_failure(record) do
      record_failure(record, output)
    end

    :ok
  end

  defp migration_failure(record) do
    case Lagrange.Hosting.execute_in_sandbox(
           record,
           {"sh", ["-c", read_command(serving(record))]},
           timeout: @read_timeout_ms,
           repair: false
         ) do
      {:ok, %{exit_status: 0, stdout: output}} when output != "" -> output
      _none -> nil
    end
  catch
    _kind, _reason -> nil
  end

  defp record_failure(record, output) do
    OperationLog.record(
      :start,
      %{
        owner_ref: record.owner_ref,
        environment_ref: record.environment_ref,
        sandbox_ref: record.id,
        duration_ms: 0,
        occurred_at: DateTime.utc_now(),
        failure_detail: detail(output)
      },
      :ok,
      & &1
    )

    SiteFacts.changed(record)
  end

  defp serving(%{workspace_path: root}) when is_binary(root), do: Slots.serving(root)
  defp serving(_record), do: :root

  defp in_env(command, nil), do: MixCommand.command(command)

  defp in_env(command, env),
    do: "MIX_ENV=#{env} sh -c " <> shell_quote(MixCommand.command(command, env: env))

  defp shell_quote(command), do: "'" <> String.replace(command, "'", ~S('\'')) <> "'"
end
