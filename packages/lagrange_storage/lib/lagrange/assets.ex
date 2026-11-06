defmodule Lagrange.Assets do
  @moduledoc """
  What a project holds that is not code (`assets/FR-001` through
  `assets/FR-008`).

  ## Why this is its own domain

  Hosting is provisioning and isolation lifecycle; an asset is content
  that outlives every sandbox a project ever had. Two mechanical consequences
  settle it beyond taste. `mix openspec.ash.sync` iterates `ash_domains`, so
  structure reaches a capability spec only where there is a domain -- a
  resource smuggled into hosting's domain would derive into `sandbox`'s spec and
  describe the wrong capability. And domain-level policies are per domain: the
  admin bypass and tenant read filter assets need are not the ones
  provisioning needs.

  The design product was the other candidate, since it already holds captured
  third-party bytes. It is about what a **run produced**, and an asset a person
  uploaded belongs to the project whether or not a run ever happens.

  ## Callers never hand-build changesets

  Principle III, as in every Ash domain here. The code interfaces
  below are the whole public surface.

  ## ⚠️ The two-phase write is sequenced here and nowhere else

  `store_upload/4` is the upload path: inspect,
  reserve, put, store. The two writes have a network round trip between them
  and there is no transaction around them, deliberately -- a database
  connection held across a call to another service turns a slow store into
  pool exhaustion somewhere unrelated, and it would not buy atomicity anyway
  because the put does not roll back.

  Calling `reserve_asset/4` on its own is legitimate but is not an upload: it
  produces a `:reserved` row that no view shows and no route serves, which is
  `assets/FR-004` working rather than a bug.
  """
  @moduledoc tier: :public
  use Lagrange.Domain,
    boundary: [check: [in: false, out: false]]

  require Logger

  alias Lagrange.Assets.Materialization
  alias Lagrange.Checksum
  alias Lagrange.Storage.Content
  alias Lagrange.Storage.Objects

  resources do
    resource Lagrange.Assets.Asset do
      define(:reserve_asset, action: :reserve, args: [:filename, :media_type])

      define(:reserve_referenced_asset,
        action: :reserve_referenced,
        args: [:filename, :media_type]
      )

      define(:reserve_generated_asset,
        action: :reserve_generated,
        args: [:filename, :media_type, :prompt, :model_ref]
      )

      define(:reserve_design_asset, action: :reserve_design, args: [:variant_id, :filename])

      define(:get_asset, action: :read, get_by: [:id])

      define(:get_design_asset,
        action: :for_variant,
        args: [:variant_id],
        get?: true,
        not_found_error?: false
      )

      # One stored asset, whatever its tenant. Authorised, it answers the
      # caller's own asset or a published library one (`assets/FR-020`); with
      # authorization off, any asset a caller has decided the reader may see.
      define(:read_stored_asset,
        action: :stored_any_tenant,
        args: [:id],
        get?: true,
        not_found_error?: false
      )

      define(:list_assets, action: :read)

      # What the assets view reads: `:stored` rows only, ordered. The filter is
      # on the action rather than in the LiveView so that "available" has one
      # definition.
      define(:list_assets_for_project, action: :for_project, args: [:project_id])

      define(:library_assets, action: :library, args: [:project_id, :kind, :q])
      define(:staff_library, action: :staff_library, args: [:collection])
      define(:publish_asset, action: :publish, args: [:collection])
      define(:withdraw_asset, action: :withdraw)

      define(:reserve_upload, action: :reserve_upload, args: [:filename, :declared_size])
      define(:confirm_upload, action: :confirm_upload)
      define(:store_asset, action: :store, args: [:byte_size, :checksum])
      define(:discard_asset, action: :discard)
      define(:record_asset_poster, action: :record_poster)
    end

    resource Lagrange.Assets.Tag do
      define(:create_tag, action: :create_tag, args: [:name])
      define(:get_tag, action: :read, get_by: [:id])
      define(:list_tags, action: :read)
      define(:rename_tag, action: :rename, args: [:name])
      define(:delete_tag, action: :delete_tag)
    end

    resource Lagrange.Assets.AssetTag do
      define(:attach_tag, action: :attach)
      define(:list_attachments, action: :read)
      define(:detach_tag, action: :detach)
    end
  end

  @doc """
  A pipeline's preflight hook: writes the project's assets into
  this run's own directory, and answers `:ok` whether or not
  that succeeded.

  ⚠️ **A failure here must not cancel or fail the run, and this is the whole
  point of the function.** No role reads the directory yet
  (`Lagrange.Assets.Materialization` says so in as many words), so a store outage
  would otherwise terminate every run in the platform over files nothing is
  asking for. The asymmetry with `:materialized_application` check is
  deliberate: a fullstack stage with no application spends its whole run
  searching for one, whereas a stage with no assets behaves exactly as it did
  before this seam existed.

  ⚠️ A project holding nothing is not a failure and logs nothing.
  `list_assets_for_project/2` answers `[]`, the directory is created empty, and
  `{:ok, []}` comes back -- `assets/FR-005/S3`.

  The failure is logged rather than swallowed, because "the agent could not
  find the picture I attached" needs an account somewhere.
  """
  @spec preflight(map(), atom(), term()) :: :ok
  def preflight(run, role, scope)

  def preflight(%{project_id: nil}, _role, _scope), do: :ok

  def preflight(run, _role, scope) do
    attribution = %{tenant_ref: run.tenant_id, run_ref: run.id}

    case Materialization.materialize(attribution, run.project_id, scope: scope) do
      {:ok, _paths} ->
        :ok

      {:error, reason} ->
        Logger.warning(
          "agents: run #{run.id} starts without its project's assets: #{inspect(reason)}"
        )

        :ok
    end
  end

  @doc """
  Stores one uploaded file: inspect the bytes, reserve the row, put the object,
  mark the row stored.

  Returns `{:ok, asset}` with the asset `:stored`, or `{:error, reason}` where
  `reason` is `Lagrange.Storage.Content`'s refusal, `Lagrange.Storage.Objects`'
  refusal, or an `Ash` error.

  Options: `:scope` (required), plus anything `Lagrange.Storage.Objects.put/4`
  takes -- `:transport` and `:max_bytes` -- so a test drives the put's failure
  paths without a container.

  ## ⚠️ Nothing is written when the bytes are refused

  `assets/FR-002` requires that a refused file leave neither a row nor an
  object, so inspection happens **before** the reserve rather than as a
  validation on it. A validation would be equivalent only until someone added
  a second create action.

  ## ⚠️ A failed put leaves the row `:reserved` on purpose

  It is not cleaned up here. `assets/FR-004` wants the residue findable -- a
  row the project's list omits and the byte route refuses, but that an operator
  can still read as incomplete. Destroying it on the way out would make a store
  outage indistinguishable from a store that was never called, which is the
  state nobody can sweep.

  ⚠️ The media type recorded is the one the **bytes** are, and it is passed to
  the put as the object's content type as well, so the store and the row cannot
  drift.
  """
  @spec store_upload(Ash.UUID.t(), String.t(), binary(), keyword()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def store_upload(project_id, filename, bytes, opts)
      when is_binary(project_id) and is_binary(filename) and is_binary(bytes) do
    {scope, object_opts} = Keyword.pop!(opts, :scope)
    tenant_id = Lagrange.Scope.tenant_id(scope)

    with {:ok, media_type} <- Content.media_type(bytes),
         {:ok, asset} <-
           reserve_asset(
             filename,
             media_type,
             %{tenant_id: tenant_id, project_id: project_id},
             scope: scope
           ),
         :ok <- Objects.put(asset.key, bytes, media_type, object_opts) do
      store_asset(asset, byte_size(bytes), Checksum.sha256(bytes), scope: scope)
    end
  end

  @doc """
  Reserves a direct upload of `declared_size` bytes into `project_id`
  (`assets/FR-016`) and answers the asset with its first part URLs. A size
  over the asset ceiling is refused before anything is presigned. A refusal
  is the bare reason (`upload_refusal/1`).

  Options: `:scope` (required), `:parts` (the part numbers to sign, default
  `[1]`), plus `Lagrange.Storage.Objects.presign_parts/4`'s `:now` and `:expires`.
  """
  @spec start_upload(Ash.UUID.t(), String.t(), pos_integer(), keyword()) ::
          {:ok,
           %{asset: Ash.Resource.Record.t(), parts: [%{part: pos_integer(), url: String.t()}]}}
          | {:error, term()}
  def start_upload(project_id, filename, declared_size, opts)
      when is_binary(project_id) and is_binary(filename) do
    {scope, opts} = Keyword.pop!(opts, :scope)
    {numbers, presign_opts} = Keyword.pop(opts, :parts, [1])

    with {:ok, asset} <-
           reserve_upload(
             filename,
             declared_size,
             %{tenant_id: scoped_tenant(scope), project_id: project_id},
             scoped(scope)
           ),
         {:ok, parts} <- upload_part_urls(asset, numbers, presign_opts) do
      {:ok, %{asset: asset, parts: parts}}
    else
      {:error, error} -> {:error, upload_refusal(error)}
    end
  end

  @doc """
  Confirms the direct upload of the asset `asset_id` (`assets/FR-016`):
  answers it `:stored`, or the bare reason it was refused.

  Options: `:scope` (required).
  """
  @spec finish_upload(Ash.UUID.t(), keyword()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def finish_upload(asset_id, opts) do
    scope = Keyword.fetch!(opts, :scope)

    with {:ok, asset} <- get_asset(asset_id, scoped(scope)),
         {:ok, stored} <- confirm_upload(asset, scoped(scope)) do
      {:ok, stored}
    else
      {:error, error} -> {:error, upload_refusal(error)}
    end
  end

  @doc """
  The reason inside an upload's refusal: `Lagrange.Storage.Content`'s or
  `Lagrange.Storage.Objects`' term, or the error itself when it carries none.
  """
  @spec upload_refusal(term()) :: term()
  def upload_refusal(%Ash.Error.Invalid{errors: errors} = error) do
    Enum.find_value(errors, error, fn
      %Lagrange.Assets.UploadRefused{reason: reason} -> reason
      _other -> nil
    end)
  end

  def upload_refusal(error), do: error

  @doc """
  Presigned URLs for parts of a reserved upload, renewable for as long as the
  upload is open (`assets/FR-016`). Each writes one part of the asset's key.
  """
  @spec upload_part_urls(Ash.Resource.Record.t(), [pos_integer()], keyword()) ::
          {:ok, [%{part: pos_integer(), url: String.t()}]} | {:error, term()}
  def upload_part_urls(asset, numbers, opts \\ [])

  def upload_part_urls(%{state: :reserved, upload_id: upload_id} = asset, numbers, opts)
      when is_binary(upload_id),
      do: Objects.presign_parts(asset.key, upload_id, numbers, opts)

  def upload_part_urls(_asset, _numbers, _opts), do: {:error, :upload_not_open}

  @doc """
  Stores one file the platform kept from a reference: reserve
  the row as `:referenced`, put the object, mark the row stored. The same
  sequence as `store_upload/4`, and it leaves the same residue when the put
  fails.

  ⚠️ The media type is taken as given, not sniffed. `Lagrange.Storage.Content`
  admits only what a person may upload, and fonts are deliberately not in it;
  the caller has already read the bytes as a font
  (its licence read from the face) and knows which kind.

  Options: `:scope` (required: an `Lagrange.Scope`, or the keyword options an
  Ash code interface takes), plus anything `Lagrange.Storage.Objects.put/4`
  takes.
  """
  @spec store_referenced(Ash.UUID.t(), String.t(), {String.t(), binary()}, keyword()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def store_referenced(project_id, filename, {media_type, bytes}, opts)
      when is_binary(project_id) and is_binary(filename) and is_binary(media_type) and
             is_binary(bytes) do
    {scope, object_opts} = Keyword.pop!(opts, :scope)

    with {:ok, asset} <-
           reserve_referenced_asset(
             filename,
             media_type,
             %{tenant_id: scoped_tenant(scope), project_id: project_id},
             scoped(scope)
           ),
         :ok <- Objects.put(asset.key, bytes, media_type, object_opts) do
      store_asset(asset, byte_size(bytes), Checksum.sha256(bytes), scoped(scope))
    end
  end

  @doc """
  Stores one image the platform generated (`assets/FR-011`): inspect the
  bytes, reserve the row as `:generated` with its prompt and model, put the
  object, mark the row stored. Bytes that are not an image are refused with
  nothing written. `filename` is a stem; the extension follows the bytes.

  Options: `:scope` (an `Lagrange.Scope` or the keyword form), `:prompt`,
  `:model_ref`, `:derived_from_id`, plus anything
  `Lagrange.Storage.Objects.put/4` takes.
  """
  @spec store_generated(Ash.UUID.t(), String.t(), binary(), keyword()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def store_generated(project_id, stem, bytes, opts)
      when is_binary(project_id) and is_binary(stem) and is_binary(bytes) do
    {scope, opts} = Keyword.pop!(opts, :scope)
    {fields, object_opts} = Keyword.split(opts, [:prompt, :model_ref, :derived_from_id])

    with {:ok, media_type} <- image_type(bytes),
         {:ok, asset} <-
           reserve_generated_asset(
             "#{stem}.#{extension(media_type)}",
             media_type,
             Keyword.fetch!(fields, :prompt),
             Keyword.fetch!(fields, :model_ref),
             %{
               tenant_id: scoped_tenant(scope),
               project_id: project_id,
               derived_from_id: fields[:derived_from_id]
             },
             scoped(scope)
           ),
         :ok <- Objects.put(asset.key, bytes, media_type, object_opts) do
      store_asset(asset, byte_size(bytes), Checksum.sha256(bytes), scoped(scope))
    end
  end

  @doc """
  Stores one completed design variant's document as an asset of `project_id`
  (`assets/FR-012`): reserve the row as `text/html`, put the object, mark the
  row stored. Once per variant: a stored asset is answered as it is, and a
  `:reserved` one left by a failed put is completed.

  Options: `:scope` (an `Lagrange.Scope` or the keyword form), `:project_id`
  and `:filename` (both required), plus anything
  `Lagrange.Storage.Objects.put/4` takes.
  """
  @spec store_design(%{id: Ash.UUID.t(), document: String.t()}, keyword()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def store_design(%{id: variant_id, document: document}, opts) when is_binary(document) do
    {scope, opts} = Keyword.pop!(opts, :scope)
    {fields, object_opts} = Keyword.split(opts, [:project_id, :filename])

    with {:ok, asset} <- design_row(variant_id, scope, fields) do
      case asset do
        %{state: :stored} ->
          {:ok, asset}

        reserved ->
          with :ok <- Objects.put(reserved.key, document, "text/html", object_opts) do
            store_asset(reserved, byte_size(document), Checksum.sha256(document), scoped(scope))
          end
      end
    end
  end

  defp design_row(variant_id, scope, fields) do
    case get_design_asset(variant_id, scoped(scope)) do
      {:ok, nil} ->
        reserve_design_asset(
          variant_id,
          Keyword.fetch!(fields, :filename),
          %{tenant_id: scoped_tenant(scope), project_id: Keyword.fetch!(fields, :project_id)},
          scoped(scope)
        )

      found ->
        found
    end
  end

  defp image_type(bytes) do
    case Content.media_type(bytes) do
      {:ok, "image/" <> _ = media_type} -> {:ok, media_type}
      {:ok, _other} -> {:error, {:unsupported_content, :not_an_image}}
      refused -> refused
    end
  end

  defp extension("image/jpeg"), do: "jpg"
  defp extension("image/" <> kind), do: kind

  # ⚠️ Either shape of scope: the web layer holds an `Lagrange.Scope`; the capture pass
  # has only the keyword form every
  # Ash code interface takes -- `[context: %{tenant_id: _}, tenant: _]`.
  defp scoped(%Lagrange.Scope{} = scope), do: [scope: scope]
  defp scoped(opts) when is_list(opts), do: opts

  defp scoped_tenant(%Lagrange.Scope{} = scope), do: Lagrange.Scope.tenant_id(scope)
  defp scoped_tenant(opts) when is_list(opts), do: opts[:tenant] || opts[:context][:tenant_id]

  @doc """
  Reads one stored asset's bytes back from the object store.

  Options: anything `Lagrange.Storage.Objects.get/2` takes.
  """
  @spec read_asset(Ash.Resource.Record.t(), keyword()) ::
          {:ok, %{body: binary(), content_type: String.t() | nil}} | {:error, term()}
  def read_asset(asset, opts \\ []), do: Objects.get(asset.key, opts)

  @doc """
  Removes one asset: its object first, then its record.

  Returns `:ok`, or `{:error, reason}` with **the record still present**.

  ## ⚠️ The record is deleted last, and the order is the requirement

  `assets/FR-006` says so in as many words: if the two cannot both be
  completed, the record is the one that survives. A record with no object is
  visible to every interface and to every later count; an object with no record
  is reachable by none of them, so it is not a residue anyone can find.

  This makes the operation re-runnable. `Lagrange.Storage.Objects.delete/2`
  answers `:ok` for a key that is already gone, so a retry after a crash
  between the two halves completes rather than failing forever on the absence
  it created.

  ⚠️ One asset. Removing everything a tenant holds at offboarding is not this
  function and is not implied by it.
  """
  @spec remove_asset(Ash.Resource.Record.t(), keyword()) :: :ok | {:error, term()}
  def remove_asset(asset, opts) do
    {scope, object_opts} = Keyword.pop!(opts, :scope)

    with :ok <- Objects.delete(asset.key, object_opts),
         :ok <- delete_poster(asset, object_opts) do
      discard_asset(asset, scoped(scope))
    end
  end

  @doc "Stores a design document's poster beside its bytes and notes it on the asset."
  @spec store_poster(Ash.Resource.Record.t(), binary(), keyword()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def store_poster(asset, bytes, opts) do
    {scope, object_opts} = Keyword.pop!(opts, :scope)

    with :ok <- Objects.put(poster_key(asset), bytes, "image/webp", object_opts) do
      record_asset_poster(asset, scoped(scope))
    end
  end

  @doc "Where a design document's poster is stored: beside its bytes."
  @spec poster_key(%{key: String.t()}) :: String.t()
  def poster_key(%{key: key}), do: key <> ".poster.webp"

  defp delete_poster(%{poster_key: key}, object_opts) when is_binary(key),
    do: Objects.delete(key, object_opts)

  defp delete_poster(_asset, _object_opts), do: :ok

  @doc """
  The tags on each of a tenant's assets, keyed by asset id.

  Options: `:scope` (required). An asset with no tags is absent from the map
  rather than present with an empty list, so a caller reads it with
  `Map.get(tags, id, [])` and cannot tell "no tags" from "asset not in this
  read" by the key alone -- which are the same thing to a renderer.

  ## ⚠️ Two scoped reads and a join in memory, not a `many_to_many` load

  `Lagrange.Assets.Asset` records the measurement: a relationship load does not
  carry the `context(:tenant_id)` these policies filter on, so `load: [:tags]`
  answers `[]` under authorisation and the truth without it. Both reads here
  are top-level and scoped, so each one is authorised the ordinary way.

  ⚠️ It reads the tenant's attachments rather than one project's. The tag
  vocabulary is tenant-wide by `assets/FR-007`, and a per-project read would
  need a filter on a column the join does not have.
  """
  @spec tags_by_asset(keyword()) :: %{Ash.UUID.t() => [Ash.Resource.Record.t()]}
  def tags_by_asset(opts) do
    vocabulary = Map.new(list_tags!(opts), &{&1.id, &1})

    list_attachments!(opts)
    |> Enum.group_by(& &1.asset_id, &Map.get(vocabulary, &1.tag_id))
    |> Map.new(fn {asset_id, tags} ->
      # ⚠️ `nil`s dropped rather than rendered. An attachment whose tag the
      # caller cannot read is not an error to surface here; it is a row the
      # tag's own policy declined, and the honest rendering of it is nothing.
      {asset_id, tags |> Enum.reject(&is_nil/1) |> Enum.sort_by(& &1.name)}
    end)
  end
end
