defmodule Lagrange.Hosting.ApplicationEnv do
  @moduledoc """
  Writes a project's application settings and secrets into a workspace as the
  file the application's start command sources (`sandbox/FR-108`,
  `sandbox/FR-242`). Settings come first, so a secret wins a name both hold;
  the AI gateway's token and address (`Lagrange.Hosting.AiToken`) come next, and
  every file ends with the origins that may frame the application.

  Modelled on `Lagrange.Hosting.Credentials`: one file at the workspace
  root, owner-only, sourced by `Lagrange.Hosting.MaterializedApp.start/1` with
  `set -a`.

  ⚠️ Sourced **before** the platform's own `.lagrange-db.env`, so a name that
  slipped past the `LAGRANGE_` refusal is overwritten by the platform's value.

  ## ⚠️ No value on a command line, none in a log

  The values travel through this file and nothing else: no `env` prefix on a
  command, no argument to `sh -c`. An inline assignment lands in `sh`'s
  world-readable argv, where a transcript can capture it. Every log line below
  names the project or the environment, never a secret.
  """
  require Ash.Query
  require Logger

  alias Lagrange.Hosting.ApplicationSecret
  alias Lagrange.Hosting.ApplicationSetting
  alias Lagrange.Hosting.Environment
  alias Lagrange.Storage.Filesystem

  @env_file ".lagrange-app.env"
  @old_env_file ".axonn-app.env"

  @doc "The file the secrets are written to, relative to the workspace root."
  @spec env_file() :: String.t()
  def env_file, do: @env_file

  @doc false
  @spec source_optional(String.t()) :: String.t()
  def source_optional(workspace) do
    "if [ -f #{workspace}/#{@env_file} ]; then . #{workspace}/#{@env_file}; " <>
      "elif [ -f #{workspace}/#{@old_env_file} ]; then . #{workspace}/#{@old_env_file}; fi"
  end

  @doc """
  The file's text: one `NAME='value'` line per secret.

  Single-quoted, with each `'` written as `'\\''`, because `sh` expands
  nothing inside single quotes -- a value holding `$`, a space or a newline
  arrives as typed.
  """
  @spec env([%{name: String.t(), secret: term()}]) :: String.t()
  def env(secrets) do
    Enum.map_join(secrets, fn %{name: name, secret: secret} ->
      "#{name}=#{quote_value(to_string(secret))}\n"
    end)
  end

  @doc """
  Writes `secrets` into `workspace`, owner-only. Returns the path written.

  ⚠️ Written even when `secrets` is empty: a removed last secret must stop
  reaching the application, and a stale file is how it would keep doing so.

  ⚠️ `workspace` must exist. Every caller writes into one that does --
  `refresh/1` checks, and the product's generation has just written
  the database credential there -- and creating it here would make a directory
  outside `Lagrange.Storage.Filesystem.ensure_workspace/1`, which is not a
  repository.
  """
  @spec install(String.t(), [map()]) :: {:ok, String.t()} | {:error, term()}
  def install(workspace, secrets) when is_binary(workspace) do
    path = Path.join(workspace, @env_file)
    text = env(secrets ++ frame_ancestors())

    with :ok <- write_private(path, text),
         :ok <- write_private(Path.join(workspace, @old_env_file), text) do
      {:ok, path}
    end
  end

  defp write_private(path, text) do
    with :ok <- File.touch(path),
         :ok <- File.chmod(path, 0o600),
         do: File.write(path, text)
  end

  defp frame_ancestors do
    case Lagrange.Hosting.Routing.Origin.studio_origins() do
      [] ->
        []

      origins ->
        value = Enum.join(origins ++ ["'self'"], " ")

        [
          %{name: "LAGRANGE_PREVIEW_FRAME_ANCESTORS", secret: value},
          %{name: "AXONN_PREVIEW_FRAME_ANCESTORS", secret: value}
        ]
    end
  end

  @doc """
  Writes the secrets of `environment_ref`'s project into `workspace`.

  the product's generation calls this beside the database credential,
  so a fresh workspace carries both files.

  ⚠️ An environment with no row writes an empty file rather than failing. A
  sandbox can be provisioned from an environment map that was never persisted
  (`Lagrange.Hosting.provision_sandbox/2`'s second clause), and an environment can
  be destroyed while its generation runs. Either way there is no project, so
  there are no secrets. Refusing the generation over that would cost the person
  their build and protect nothing, so this writes the empty file and logs it.
  """
  @spec install_for_environment(String.t(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def install_for_environment(workspace, environment_ref) when is_binary(workspace) do
    with {:ok, environment} <-
           Ash.get(Environment, environment_ref, authorize?: false, not_found_error?: false),
         {:ok, secrets} <- environment_secrets(environment, environment_ref) do
      install(workspace, secrets)
    end
  end

  defp environment_secrets(nil, environment_ref) do
    Logger.info(
      "environment #{environment_ref} has no row; its workspace gets an empty " <>
        "application secrets file"
    )

    {:ok, []}
  end

  defp environment_secrets(environment, _environment_ref),
    do: deliverables(environment.project_id)

  @doc """
  Rewrites the file in every workspace of `project_ref` that exists.

  The environments and the values are both read now, not when the rewrite was
  asked for, so a secret removed in between is not written back. A workspace
  that does not exist yet is skipped: it gets the file from the generation that
  creates it, and making a directory here would make one outside the one door
  `Lagrange.Storage.Filesystem.ensure_workspace/1` is.

  Returns `:ok` only when every existing workspace was written.
  """
  @spec refresh(String.t()) :: :ok | {:error, term()}
  def refresh(project_ref) do
    with {:ok, environments} <- environments(project_ref),
         {:ok, secrets} <- deliverables(project_ref) do
      environments
      |> Enum.map(&write_existing(&1, secrets))
      |> Enum.find(:ok, &(&1 != :ok))
    end
  end

  defp write_existing(environment, secrets) do
    case Filesystem.workspace_for(environment.owner_ref, environment.id) do
      {:ok, path} when is_binary(path) ->
        if File.dir?(path), do: written(install(path, secrets), environment), else: :ok

      _no_workspace ->
        :ok
    end
  end

  defp written({:ok, _path}, _environment), do: :ok

  defp written({:error, reason}, environment) do
    Logger.warning(
      "application secrets not written into the workspace of environment " <>
        "#{environment.id}: #{inspect(reason)}"
    )

    {:error, {:application_env, environment.id, reason}}
  end

  defp environments(project_ref) do
    Environment
    |> Ash.Query.filter(project_id == ^project_ref)
    |> Ash.read(authorize?: false)
  end

  @doc """
  The plain values of `project_ref`'s application secrets, for a screen that
  must refuse to publish any of them. Never log the result.
  """
  @spec values(String.t() | nil) :: {:ok, [String.t()]} | {:error, term()}
  def values(nil), do: {:ok, []}

  def values(project_ref) do
    with {:ok, secrets} <- secrets(project_ref) do
      {:ok, Enum.map(secrets, &to_string(&1.secret))}
    end
  end

  defp deliverables(project_ref) do
    with {:ok, settings} <- settings(project_ref),
         {:ok, secrets} <- secrets(project_ref) do
      {:ok, settings ++ secrets ++ Lagrange.Hosting.AiToken.deliverables(project_ref)}
    end
  end

  defp settings(project_ref) do
    with {:ok, rows} <-
           ApplicationSetting
           |> Ash.Query.for_read(:for_project, %{project_ref: project_ref})
           |> Ash.read(authorize?: false) do
      {:ok,
       for row <- rows, value = ApplicationSetting.effective(row), value != nil do
         %{name: row.name, secret: value}
       end}
    end
  end

  # ⚠️ `authorize?: false` is what admits this read at all: `for_install`
  # refuses every caller holding an actor.
  #
  # A declared row with no value takes its platform default, when there is
  # one tenant code may see, and is left out otherwise: an unset name in the
  # file would read as an empty value.
  defp secrets(project_ref) do
    with {:ok, rows} <-
           ApplicationSecret
           |> Ash.Query.for_read(:for_install, %{project_ref: project_ref})
           |> Ash.read(authorize?: false) do
      {:ok, Enum.flat_map(rows, &deliverable/1)}
    end
  end

  defp deliverable(%{secret: nil, default: nil}), do: []

  defp deliverable(%{secret: nil} = row) do
    case default_value(row.default) do
      nil -> []
      value -> if live?(value), do: refused(row), else: [%{row | secret: value}]
    end
  end

  defp deliverable(row), do: [row]

  @doc """
  Whether the platform default named `default` stands in for a secret with
  no value of its own: one is configured, and it is not a live credential.
  Answers a boolean so the value never leaves here.
  """
  @spec default_in_use?(String.t() | nil) :: boolean()
  def default_in_use?(nil), do: false

  def default_in_use?(default) do
    case default_value(default) do
      nil -> false
      value -> not live?(value)
    end
  end

  defp default_value(name) do
    case Map.get(
           Lagrange.Config.get_env(:lagrange_hosting, :blueprint_secret_defaults, %{}),
           name
         ) do
      value when is_binary(value) -> non_empty(value)
      _none -> nil
    end
  end

  defp non_empty(""), do: nil
  defp non_empty(value), do: value

  defp live?(value), do: LagrangePayments.Key.mode(value) == :live

  # The record names the secret and the project, never the value.
  defp refused(row) do
    :telemetry.execute(
      [:lagrange, :hosting, :default_secret_refused],
      %{count: 1},
      %{name: row.name, project_ref: row.project_ref, default: row.default}
    )

    Logger.warning(
      "platform default #{row.default} for #{row.name} in project " <>
        "#{row.project_ref} is a live credential; not delivered"
    )

    []
  end

  defp quote_value(value), do: "'" <> String.replace(value, "'", "'\\''") <> "'"
end
