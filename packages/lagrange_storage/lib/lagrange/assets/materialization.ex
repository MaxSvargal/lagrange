defmodule Lagrange.Assets.Materialization do
  @moduledoc """
  Writes the assets a run is entitled to into that run's own directory, as
  files. The other byte path is the web layer's asset download.

  The agent gets files only: no credential, no URL, no second authorisation
  path, so there is no token in its environment for a prompt to exfiltrate.

  Entitlement is `Lagrange.Assets.list_assets_for_project/2` for the supplied
  scope, which also limits to `:stored` rows.

  A file is named `<asset id><extension>`, the extension from the derived media
  type; the uploader's filename never reaches the filesystem (see
  `Lagrange.Storage.Objects.key/1`).

  Each asset streams to its file, so the object's size costs no memory, and a
  file already there at the asset's size is not fetched again (`assets/FR-024`).

  Nothing reads these files yet: no role is given the directory.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Assets
  alias Lagrange.Storage.Filesystem
  alias Lagrange.Storage.Objects

  # Types `Lagrange.Storage.Content` can return. An unlisted type gets no
  # extension rather than a guessed one.
  @extensions %{
    "image/png" => ".png",
    "image/jpeg" => ".jpg",
    "image/gif" => ".gif",
    "image/webp" => ".webp",
    "application/pdf" => ".pdf",
    "text/plain" => ".txt"
  }

  @doc """
  The directory one run's assets are written to: `<run path>/assets`.

  Takes the attribution map `Lagrange.Storage.Filesystem.run_path/1` takes and
  returns its refusals unchanged. It does not create the directory, so it can
  be called just to ask where a run's assets are.
  """
  @spec directory(map()) :: {:ok, String.t()} | {:error, term()}
  def directory(attribution) do
    with {:ok, run_path} <- Filesystem.run_path(attribution) do
      {:ok, Path.join(run_path, "assets")}
    end
  end

  @doc """
  Writes a project's stored assets into the run's asset directory.

  Returns `{:ok, paths}` with one path per asset, or `{:error, reason}` — the
  path refusals of `directory/1`, or `Lagrange.Storage.Objects`' refusals if the
  bytes cannot be read.

  Options: `:scope` (required), plus anything
  `Lagrange.Storage.Objects.stream_to/3` takes.

  Fails on the first asset it cannot fetch, so a run never silently works
  from a subset.
  """
  @spec materialize(map(), Ash.UUID.t(), keyword()) :: {:ok, [String.t()]} | {:error, term()}
  def materialize(attribution, project_id, opts) do
    {scope, object_opts} = Keyword.pop!(opts, :scope)

    with {:ok, directory} <- directory(attribution),
         {:ok, assets} <- Assets.list_assets_for_project(project_id, scope: scope),
         :ok <- File.mkdir_p(directory) do
      write_each(assets, directory, object_opts)
    end
  end

  defp write_each(assets, directory, object_opts) do
    Enum.reduce_while(assets, {:ok, []}, fn asset, {:ok, written} ->
      path = Path.join(directory, filename(asset))

      case ensure_file(asset, path, object_opts) do
        :ok -> {:cont, {:ok, written ++ [path]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp ensure_file(%{byte_size: size} = asset, path, object_opts) do
    case File.stat(path) do
      {:ok, %{size: ^size}} -> :ok
      _absent_or_short -> download(asset.key, path, object_opts)
    end
  end

  # Through a sibling name, so a stream that breaks leaves no short file for an
  # agent to read as the asset.
  defp download(key, path, object_opts) do
    part = path <> ".part"

    with {:ok, _file} <- stream_part(key, part, object_opts),
         :ok <- renamed(part, path) do
      :ok
    else
      {:error, reason} ->
        File.rm(part)
        {:error, reason}
    end
  end

  defp stream_part(key, part, object_opts) do
    Objects.stream_to(key, File.stream!(part), object_opts)
  rescue
    error in File.Error -> {:error, {:asset_not_written, error.reason}}
  end

  defp renamed(part, path) do
    with {:error, reason} <- File.rename(part, path), do: {:error, {:asset_not_written, reason}}
  end

  defp filename(%{id: id, media_type: media_type}) do
    id <> Map.get(@extensions, media_type, "")
  end

  # A captured page keeps more types than an upload: fonts, vectors, scripts.
  # An unknown type keeps no extension, as above.
  @linked_extensions Map.merge(@extensions, %{
                       "image/svg+xml" => ".svg",
                       "image/avif" => ".avif",
                       "image/x-icon" => ".ico",
                       "font/woff2" => ".woff2",
                       "font/woff" => ".woff",
                       "font/ttf" => ".ttf",
                       "font/otf" => ".otf",
                       "video/mp4" => ".mp4",
                       "video/webm" => ".webm",
                       "text/css" => ".css",
                       "text/javascript" => ".js",
                       "application/javascript" => ".js"
                     })

  # A platform asset path in a document, as a captured design
  # leaves it: `/assets/<uuid>`, not followed by more of a path.
  @linked_path ~r"/assets/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})(?![0-9a-zA-Z._/-])"

  @typedoc "One asset a design's documents link, copied into its application."
  @type linked :: %{id: Ash.UUID.t(), path: String.t(), file: String.t(), bytes: binary()}

  @doc """
  The assets `documents` link by platform path that the scope may read, with
  their bytes, for the application a design is materialized into.

  Each is read through `:reader`, a function from an asset id to
  `{:ok, asset | nil}` that the caller scopes to its builder, so an
  application carries exactly what its builder could see. It is served at
  `path` (`/assets/<id><extension>`) from `file`; the extension comes from the
  media type because a browser draws an SVG only when served as one.

  An unreadable or unfetchable asset is logged and left out, never a refusal:
  the application still builds, pointing at the platform's path.
  """
  @spec linked([String.t()], keyword()) :: [linked()]
  def linked(documents, opts) do
    {reader, object_opts} = Keyword.pop!(opts, :reader)

    documents
    |> Enum.flat_map(&Regex.scan(@linked_path, &1, capture: :all_but_first))
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.flat_map(&copy(&1, reader, object_opts))
  end

  @doc """
  `document` with each of `linked`'s platform paths replaced by the path the
  application serves the copy at.
  """
  @spec relink(String.t(), [linked()]) :: String.t()
  def relink(document, []), do: document

  def relink(document, linked) do
    paths = Map.new(linked, &{&1.id, &1.path})

    Regex.replace(@linked_path, document, fn whole, id -> Map.get(paths, id, whole) end)
  end

  defp copy(id, reader, object_opts) do
    with {:ok, %{state: :stored} = asset} <- reader.(id),
         {:ok, %{body: bytes}} <- Objects.get(asset.key, object_opts) do
      name = id <> Map.get(@linked_extensions, asset.media_type, "")
      [%{id: id, path: "/assets/" <> name, file: "priv/static/assets/" <> name, bytes: bytes}]
    else
      other ->
        Logger.warning("assets: linked asset #{id} not copied: #{inspect(other)}")
        []
    end
  end
end
