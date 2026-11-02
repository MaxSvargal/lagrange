defmodule Lagrange.Tenancy.Export do
  @moduledoc """
  Exports an organization's content to one archive (`tenancy/FR-031`): a
  JSONL file per resource the purge removes, read from the same
  declarations, its stored objects under `objects/`, and `manifest.json`.
  Attributes Ash marks sensitive are always left out. Each part is stored
  as it finishes and recorded on the `Lagrange.Tenancy.ExportRun`, so a
  retry resumes at the next part. The archive is mailed by a link that
  expires in 24 hours and is removed after 7 days.

  Before a purge (`tenancy/FR-032`) the purge waits for the export, up to
  `:window_seconds` (6 hours by default), and then proceeds with the
  failure recorded. `config :lagrange_kernel, Lagrange.Tenancy.Export,
  before_purge: false` turns the pre-purge export off.
  """
  @moduledoc tier: :internal

  require Ash.Expr
  require Ash.Query
  require Logger

  alias Lagrange.Tenancy.ExportDownload
  alias Lagrange.Tenancy.ExportRun
  alias Lagrange.Tenancy.Lifecycle
  alias Lagrange.Tenancy.Purge

  @batch 500
  @link_seconds 24 * 60 * 60
  @keep_seconds 7 * 24 * 60 * 60
  @window_seconds 6 * 60 * 60
  @schema_version 1

  @doc """
  The repo of the export's records (`platform/FR-078`): reads, which name no
  tenant, go through the system repo; writes through the platform repo.
  """
  @spec repo(module(), :read | :mutate) :: module()
  def repo(_resource, :read), do: Lagrange.Resource.system_repo()
  def repo(_resource, :mutate), do: Lagrange.Resource.repo()

  @doc "`config :lagrange_kernel, Lagrange.Tenancy.Export`."
  @spec config() :: keyword()
  def config, do: Lagrange.Config.get_env(:lagrange_kernel, __MODULE__, [])

  @doc """
  The exported resources, in the purge's order, as `{resource, key}`, and the
  tables left out with their `export_reason`.
  """
  @spec parts() :: {[{module(), atom()}], %{String.t() => String.t()}}
  def parts do
    keys = Map.new(Lagrange.Tenancy.Content.resources())

    entries =
      Enum.flat_map(Purge.steps(), fn {resource, key, children} ->
        Enum.map(children, fn {child, _attribute} -> {child, keys[child]} end) ++
          [{resource, key}]
      end)

    {exported, skipped} = Enum.split_with(entries, fn {resource, _key} -> exported?(resource) end)

    {exported,
     Map.new(skipped, fn {resource, _key} ->
       {:ok, reason} = Lagrange.Resource.Info.tenant_content_export_reason(resource)
       {table(resource), reason}
     end)}
  end

  @doc "Queues the pre-purge export unless it is off, running, or already made."
  @spec before_purge(Ecto.UUID.t()) :: :ok | {:error, term()}
  def before_purge(tenant_id) do
    cond do
      config()[:before_purge] == false ->
        :ok

      latest(tenant_id, :before_purge) != nil or in_flight(tenant_id) != nil ->
        :ok

      true ->
        case Ash.create(ExportRun, %{tenant_id: tenant_id},
               action: :before_purge,
               authorize?: false
             ) do
          {:ok, _run} -> :ok
          {:error, reason} -> {:error, reason}
        end
    end
  end

  @doc """
  `:ok` when the purge may remove the organization's rows, or `{:snooze,
  seconds}` while its export runs. An export older than the window is failed
  and alerted, and the purge proceeds.
  """
  @spec await(Ecto.UUID.t()) :: :ok | {:snooze, pos_integer()}
  def await(tenant_id) do
    window = config()[:window_seconds] || @window_seconds

    case in_flight(tenant_id) do
      nil ->
        :ok

      run ->
        if DateTime.diff(DateTime.utc_now(), run.inserted_at) < window do
          {:snooze, 60}
        else
          fail(run, "did not finish within the purge's window of #{window} seconds")
          :ok
        end
    end
  end

  @doc "Writes the export's remaining parts, then its archive, and mails the link."
  @spec run(Ecto.UUID.t()) :: :ok | {:error, term()}
  def run(export_id) do
    case Ash.get(ExportRun, export_id, authorize?: false) do
      {:ok, %{state: state}} when state in [:finished, :failed] -> :ok
      {:ok, run} -> write(run)
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Records the export's failure and alerts the operators."
  @spec fail(ExportRun.t(), term()) :: :ok
  def fail(run, reason) do
    message = if is_binary(reason), do: reason, else: inspect(reason)
    Ash.update!(run, %{failure: message}, action: :fail, authorize?: false)

    Logger.error("tenant export failed; the purge proceeds without it",
      tenant_id: run.tenant_id,
      export_id: run.id,
      reason: message
    )

    :telemetry.execute([:lagrange, :tenancy, :export_failed], %{count: 1}, %{
      tenant_id: run.tenant_id,
      export_id: run.id,
      reason: message
    })
  end

  @doc """
  The archive's short-lived URL for a link's `token`, for `:actor` when it was
  mailed to their address or they are a member of the organization, recording
  the download (`:actor`, `:ip`). Refuses a token that names no archive, one
  whose link expired or whose archive was removed, nobody signed in, and
  anyone else.
  """
  @spec download(String.t(), keyword()) ::
          {:ok, String.t()} | {:error, :not_found | :expired | :signed_out | :refused | term()}
  def download(token, opts \\ []) when is_binary(token) do
    with {:ok, run} <- by_token(token),
         :ok <- live(run),
         {:ok, actor} <- admitted(run, opts[:actor]),
         {:ok, _} <-
           Ash.create(
             ExportDownload,
             %{export_id: run.id, tenant_id: run.tenant_id, user_id: actor.id, ip: opts[:ip]},
             action: :record,
             authorize?: false
           ) do
      store(:export_url, [run.tenant_id, run.id, "archive.zip"])
    end
  end

  defp admitted(_run, nil), do: {:error, :signed_out}

  defp admitted(run, %{email: email, confirmed_at: %DateTime{}} = actor) do
    current = List.flatten(Lifecycle.collect(:export_recipients, [run.tenant_id]))

    if address(email) in Enum.map(run.recipients ++ current, &address/1),
      do: {:ok, actor},
      else: {:error, :refused}
  end

  defp admitted(_run, _actor), do: {:error, :refused}

  defp address(email), do: email |> to_string() |> String.downcase()

  @doc "Removes every archive past its 7 days."
  @spec remove_expired() :: :ok | {:error, term()}
  def remove_expired do
    ExportRun
    |> Ash.read!(action: :expired, authorize?: false)
    |> Enum.reduce_while(:ok, fn run, :ok ->
      case store(:delete_export, [run.tenant_id, run.id]) do
        :ok ->
          Ash.update!(run, %{}, action: :remove_archive, authorize?: false)
          {:cont, :ok}

        {:error, reason} ->
          {:halt, {:error, reason}}
      end
    end)
  end

  defp write(run) do
    run =
      if run.state == :pending,
        do: Ash.update!(run, %{}, action: :start, authorize?: false),
        else: run

    dir = Path.join(System.tmp_dir!(), "lagrange-export-#{run.id}")
    File.mkdir_p!(dir)

    try do
      {exported, skipped} = parts()

      with {:ok, run} <- write_parts(run, exported, dir),
           {:ok, manifest} <- assemble(run, exported, skipped, dir),
           :ok <-
             store(:put_export, [
               run.tenant_id,
               run.id,
               "archive.zip",
               Path.join(dir, "archive.zip")
             ]) do
        deliver(run, manifest)
      end
    after
      File.rm_rf(dir)
    end
  end

  defp write_parts(run, exported, dir) do
    Enum.reduce_while(exported, {:ok, run}, fn {resource, key}, {:ok, run} ->
      name = part(resource)

      if table(resource) in run.done do
        {:cont, {:ok, run}}
      else
        path = Path.join(dir, name)
        count = write_rows(resource, key, run.tenant_id, path)

        case store(:put_export, [run.tenant_id, run.id, name, path]) do
          :ok ->
            {:cont,
             {:ok,
              Ash.update!(run, %{table: table(resource), count: count},
                action: :record_part,
                authorize?: false
              )}}

          {:error, reason} ->
            {:halt, {:error, reason}}
        end
      end
    end)
  end

  defp assemble(run, exported, skipped, dir) do
    with :ok <- fetch_parts(run, exported, dir),
         {:ok, objects, missing} <- copy_objects(run.tenant_id, dir) do
      manifest = %{
        "schema_version" => @schema_version,
        "tenant_id" => run.tenant_id,
        "export_id" => run.id,
        "started_at" => run.inserted_at,
        "finished_at" => DateTime.utc_now(),
        "resources" =>
          Map.new(exported, fn {resource, _key} ->
            {table(resource), run.counts[table(resource)]}
          end),
        "skipped" => skipped,
        "objects" => length(objects),
        "missing_objects" => missing
      }

      File.write!(Path.join(dir, "manifest.json"), Jason.encode!(manifest, pretty: true))

      files =
        ["manifest.json" | Enum.map(exported, fn {resource, _key} -> part(resource) end)] ++
          objects

      archive = String.to_charlist(Path.join(dir, "archive.zip"))

      case :zip.create(archive, Enum.map(files, &String.to_charlist/1),
             cwd: String.to_charlist(dir)
           ) do
        {:ok, _} -> {:ok, manifest}
        {:error, reason} -> {:error, {:zip_failed, reason}}
      end
    end
  end

  defp fetch_parts(run, exported, dir) do
    Enum.reduce_while(exported, :ok, fn {resource, _key}, :ok ->
      path = Path.join(dir, part(resource))

      if File.exists?(path) do
        {:cont, :ok}
      else
        case store(:get_export, [run.tenant_id, run.id, part(resource), path]) do
          :ok -> {:cont, :ok}
          :missing -> {:halt, {:error, {:part_missing, table(resource)}}}
          other -> {:halt, other}
        end
      end
    end)
  end

  defp copy_objects(tenant_id, dir) do
    keys =
      :export_objects
      |> Lifecycle.collect([tenant_id])
      |> Enum.flat_map(fn
        {:ok, keys} -> keys
        {:error, reason} -> throw({:objects_unlisted, reason})
      end)
      |> Enum.uniq()

    {copied, missing} =
      Enum.reduce(keys, {[], []}, fn key, {copied, missing} ->
        name = Path.join("objects", key |> String.split("/", parts: 2) |> List.last())
        path = Path.join(dir, name)
        File.mkdir_p!(Path.dirname(path))

        case store(:export_object, [key, path]) do
          :ok ->
            {[name | copied], missing}

          other ->
            Logger.warning("tenant export: a stored object is missing",
              tenant_id: tenant_id,
              reason: inspect(other)
            )

            {copied, [key | missing]}
        end
      end)

    {:ok, Enum.reverse(copied), Enum.reverse(missing)}
  catch
    {:objects_unlisted, reason} -> {:error, reason}
  end

  defp deliver(run, manifest) do
    token = 32 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
    now = DateTime.utc_now()

    run =
      Ash.update!(
        run,
        %{
          manifest: manifest,
          token_hash: hash(token),
          link_expires_at: DateTime.add(now, @link_seconds, :second),
          expires_at: DateTime.add(now, @keep_seconds, :second)
        },
        action: :finish,
        authorize?: false
      )

    mail(run, token)
  end

  defp mail(%{recipients: []} = run, _token) do
    Logger.error("tenant export finished with no one to mail its link to",
      tenant_id: run.tenant_id,
      export_id: run.id
    )
  end

  defp mail(run, token) do
    link = (config()[:link_base] || default_link_base()) <> token

    email =
      Swoosh.Email.new(
        to: run.recipients,
        from: Lagrange.Mailer.Identity.from(),
        subject: "Your organization's data export is ready",
        text_body: """
        The export of your organization's data is ready to download:

        #{link}

        The link works for 24 hours. The archive is removed after 7 days.
        """
      )

    case Lagrange.Mailer.deliver(email) do
      {:ok, _} ->
        :ok

      {:error, reason} ->
        Logger.error("tenant export link not mailed", export_id: run.id, reason: inspect(reason))
    end

    :ok
  end

  defp default_link_base,
    do: to_string(Lagrange.Config.get_env(:lagrange_kernel, :identity_base_url)) <> "/exports/"

  defp write_rows(resource, key, tenant_id, path) do
    fields =
      for attribute <- Ash.Resource.Info.attributes(resource),
          not attribute.sensitive?,
          do: attribute.name

    File.open!(path, [:write, :binary], fn file ->
      rows(resource, key, tenant_id, fields, file, nil, 0)
    end)
  end

  defp rows(resource, key, tenant_id, fields, file, last, count) do
    primary_key = Ash.Resource.Info.primary_key(resource)

    query =
      resource
      |> Ash.Query.filter(^Ash.Expr.ref(key) == ^tenant_id)
      |> Ash.Query.sort(Enum.map(primary_key, &{&1, :asc}))
      |> Ash.Query.limit(@batch)

    query = if last, do: Ash.Query.filter(query, ^Purge.after_row(primary_key, last)), else: query
    {:ok, ecto} = Ash.Query.data_layer_query(query)

    case Lagrange.Resource.system_repo().all(ecto) do
      [] ->
        count

      batch ->
        IO.binwrite(file, Enum.map(batch, &[Jason.encode!(json(Map.take(&1, fields))), ?\n]))
        rows(resource, key, tenant_id, fields, file, List.last(batch), count + length(batch))
    end
  end

  defp json(%DateTime{} = value), do: value
  defp json(%NaiveDateTime{} = value), do: value
  defp json(%Date{} = value), do: value
  defp json(%Time{} = value), do: value
  defp json(%Decimal{} = value), do: value
  defp json(%Ash.CiString{} = value), do: to_string(value)
  defp json(%{__struct__: _} = value), do: value |> Map.from_struct() |> json()
  defp json(value) when is_map(value), do: Map.new(value, fn {k, v} -> {k, json(v)} end)
  defp json(value) when is_list(value), do: Enum.map(value, &json/1)
  defp json(value) when is_tuple(value), do: value |> Tuple.to_list() |> json()

  defp json(value) when is_binary(value) do
    if String.valid?(value), do: value, else: %{"base64" => Base.encode64(value)}
  end

  defp json(value), do: value

  defp store(step, args) do
    case Lifecycle.first(step, args) do
      {:ok, answer} -> answer
      :none -> {:error, {:no_export_store, step}}
    end
  end

  defp by_token(token) do
    case ExportRun
         |> Ash.Query.for_read(:by_token_hash, %{token_hash: hash(token)})
         |> Ash.read_one(authorize?: false) do
      {:ok, nil} -> {:error, :not_found}
      {:ok, run} -> {:ok, run}
      {:error, reason} -> {:error, reason}
    end
  end

  defp live(%{state: :finished, archive_removed_at: nil, link_expires_at: expires}) do
    if DateTime.compare(expires, DateTime.utc_now()) == :gt, do: :ok, else: {:error, :expired}
  end

  defp live(_run), do: {:error, :expired}

  defp in_flight(tenant_id) do
    ExportRun
    |> Ash.Query.for_read(:in_flight, %{tenant_id: tenant_id})
    |> Ash.read!(authorize?: false)
    |> List.first()
  end

  defp latest(tenant_id, trigger) do
    ExportRun
    |> Ash.Query.for_read(:latest, %{tenant_id: tenant_id, trigger: trigger})
    |> Ash.read!(authorize?: false)
    |> List.first()
  end

  defp exported?(resource),
    do: Lagrange.Resource.Info.tenant_content_export(resource) != {:ok, false}

  defp hash(token), do: :sha256 |> :crypto.hash(token) |> Base.encode16(case: :lower)
  defp part(resource), do: table(resource) <> ".jsonl"
  defp table(resource), do: AshPostgres.DataLayer.Info.table(resource)
end
