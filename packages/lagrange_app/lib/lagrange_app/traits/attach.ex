defmodule LagrangeApp.Traits.Attach do
  @moduledoc """
  Stores the file a form sent for a record in the record's file table,
  within the item's size and types, and reads it back (`design/FR-375`).
  """

  use Ash.Resource.Change

  require Logger

  defmodule Refused do
    @moduledoc "A file the browser held back before sending it, with why: `:too_large` or another upload error."
    defstruct [:reason, :filename]
  end

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def change(changeset, opts, _context) do
    field = Keyword.fetch!(opts, :field)
    max = Keyword.fetch!(opts, :max_bytes)
    types = Keyword.get(opts, :types, [])

    case upload(Ash.Changeset.get_argument(changeset, field), max) do
      nil ->
        changeset

      :too_large ->
        too_large(changeset, field, max)

      {:ok, file} ->
        if allowed?(file, types),
          do: Ash.Changeset.after_action(changeset, &store(&1, &2, file, opts)),
          else: refused_type(changeset, field, types)
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  @doc "The latest file of each field attached to the record `id`, without its bytes, by field name."
  def attached(file, link, id, tenant) do
    file
    |> Ash.Query.new()
    |> Ash.Query.do_filter([{link, id}])
    |> Ash.Query.select([:id, :field, :name, :size, :content_type])
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!(authorize?: false, tenant: tenant)
    |> Map.new(&{&1.field, &1})
  rescue
    error ->
      Logger.warning("attached files unread: " <> Exception.message(error))
      %{}
  end

  @doc "The latest file of `field` attached to the record `id`, with its bytes, or nil."
  def fetch(file, link, id, field, tenant) do
    file
    |> Ash.Query.new()
    |> Ash.Query.do_filter([{link, id}, {:field, to_string(field)}])
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one(authorize?: false, tenant: tenant)
    |> case do
      {:ok, found} -> found
      {:error, _error} -> nil
    end
  end

  defp upload(%__MODULE__.Refused{reason: :too_large}, _max), do: :too_large
  defp upload(%__MODULE__.Refused{}, _max), do: nil

  defp upload(%{path: path, filename: name} = upload, max) when is_binary(path) and name != "" do
    case File.stat(path) do
      {:ok, %{size: size}} when size > max -> :too_large
      {:ok, _stat} -> file(File.read!(path), name, upload)
      {:error, _reason} -> nil
    end
  end

  defp upload(%{data: data, filename: name} = upload, max) when is_binary(data) do
    if byte_size(data) > max, do: :too_large, else: file(data, name, upload)
  end

  defp upload(nil, _max), do: nil
  defp upload("", _max), do: nil

  defp upload(other, _max) do
    Logger.warning("file input ignored: " <> inspect(other, limit: 5, printable_limit: 80))
    nil
  end

  defp file(data, name, upload) do
    {:ok,
     %{
       data: data,
       name: Path.basename(to_string(name)),
       content_type: Map.get(upload, :content_type) || "application/octet-stream",
       size: byte_size(data)
     }}
  end

  defp allowed?(_file, []), do: true

  defp allowed?(file, types) do
    extension = file.name |> Path.extname() |> String.trim_leading(".") |> String.downcase()
    Enum.any?(types, &(String.downcase(&1) in [extension, String.downcase(file.content_type)]))
  end

  defp store(changeset, record, file, opts) do
    resource = Keyword.fetch!(opts, :file)
    link = Keyword.fetch!(opts, :link)

    owner =
      for key <- [:visitor_id, :user_id, :organization_id],
          Ash.Resource.Info.attribute(resource, key),
          into: %{},
          do: {key, Map.get(record, key)}

    attrs =
      file
      |> Map.merge(owner)
      |> Map.merge(%{:field => to_string(Keyword.fetch!(opts, :field)), link => record.id})

    Ash.Seed.seed!(resource, attrs, tenant: changeset.tenant)
    {:ok, record}
  end

  defp too_large(changeset, field, max),
    do:
      Ash.Changeset.add_error(changeset,
        field: field,
        message: "is larger than %{limit}",
        vars: [limit: limit(max)]
      )

  defp refused_type(changeset, field, types) do
    named = types |> Enum.map(&String.upcase/1) |> Enum.join(" or ")

    Ash.Changeset.add_error(changeset,
      field: field,
      message: "must be a %{types} file",
      vars: [types: named]
    )
  end

  defp limit(max) when max >= 1_048_576, do: "#{div(max, 1_048_576)} MB"
  defp limit(max) when max >= 1024, do: "#{div(max, 1024)} KB"
  defp limit(max), do: "#{max} bytes"
end
