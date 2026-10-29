defmodule Lagrange.Hosting.Attachments do
  @moduledoc """
  The attachment interface `Lagrange.Hosting` exposes (`sandbox/FR-251`), each
  call but `occupant/2` keyed by the holder's reference. Each takes `scope:`
  or the owner's `actor:`; an attachment belongs to the actor's owner.
  """

  require Ash.Query

  alias Lagrange.Hosting.{Actor, Attachment}

  @type holder_ref :: Ecto.UUID.t()
  @type result :: {:ok, Attachment.t()} | {:error, term()}

  @doc """
  Attaches `holder_ref` to `attrs.environment_id`, taking up its reservation
  when it holds one; refused while another holder is attached.
  """
  @spec attach(holder_ref(), map(), keyword()) :: result()
  def attach(holder_ref, attrs, opts \\ []) do
    opts = owner_opts(opts)

    case attachment(holder_ref, opts) do
      {:ok, %Attachment{attached_at: nil, detached_at: nil} = reserved} ->
        environment_id = attr(attrs, :environment_id) || reserved.environment_id
        do_update(reserved, :take_up, %{environment_id: environment_id}, opts)

      {:ok, _none_or_attached} ->
        create(:attach, holder_ref, attrs, opts)

      error ->
        error
    end
  end

  @doc """
  Reserves `attrs.environment_id` for `holder_ref` without holding it: the
  holder keeps its environment until it attaches, and another holder may
  attach meanwhile.
  """
  @spec reserve(holder_ref(), map(), keyword()) :: result()
  def reserve(holder_ref, attrs, opts \\ []),
    do: create(:reserve, holder_ref, attrs, owner_opts(opts), [:sandbox_ref, :provisioned?])

  defp create(action, holder_ref, attrs, opts, extra \\ []) do
    Attachment
    |> Ash.Changeset.for_create(
      action,
      attrs
      |> take(extra)
      |> Map.merge(%{
        owner_ref: get_in(opts, [:actor, :owner_ref]),
        holder_ref: holder_ref,
        environment_id: attr(attrs, :environment_id)
      }),
      opts
    )
    |> Ash.create()
  end

  @spec record_sandbox(holder_ref(), map(), keyword()) :: result()
  def record_sandbox(holder_ref, attrs, opts \\ []) do
    update(holder_ref, :record_sandbox, take(attrs, [:sandbox_ref, :provisioned?]), opts)
  end

  @spec record_start(holder_ref(), map(), keyword()) :: result()
  def record_start(holder_ref, attrs, opts \\ []) do
    update(holder_ref, :record_start, take(attrs, [:start_commit_sha, :migrations_before]), opts)
  end

  @spec record_restore(holder_ref(), map(), keyword()) :: result()
  def record_restore(holder_ref, restore, opts \\ []) do
    update(holder_ref, :record_restore, %{restore: restore}, opts)
  end

  @doc """
  Detaches `holder_ref`, at `at:` when given. `release?: false` keeps its
  sandbox. A holder that never attached answers `{:ok, nil}`.
  """
  @spec detach(holder_ref(), keyword()) :: {:ok, Attachment.t() | nil} | {:error, term()}
  def detach(holder_ref, opts \\ []) do
    {release?, opts} = Keyword.pop(opts, :release?, true)
    {at, opts} = Keyword.pop(opts, :at)
    opts = owner_opts(opts)

    case attachment(holder_ref, opts) do
      {:ok, nil} -> {:ok, nil}
      {:ok, attachment} -> do_update(attachment, :detach, %{release?: release?, at: at}, opts)
      error -> error
    end
  end

  @spec attachment(holder_ref(), keyword()) :: {:ok, Attachment.t() | nil} | {:error, term()}
  def attachment(holder_ref, opts \\ []) do
    Attachment
    |> Ash.Query.for_read(:for_holder, %{holder_ref: holder_ref}, owner_opts(opts))
    |> Ash.read_one()
  end

  @doc "The holder attached to `environment_id` now, or `nil`."
  @spec occupant(Ecto.UUID.t(), keyword()) :: holder_ref() | nil
  def occupant(environment_id, opts \\ []) do
    Attachment
    |> Ash.Query.for_read(:occupant, %{environment_id: environment_id}, owner_opts(opts))
    |> Ash.Query.select([:holder_ref])
    |> Ash.read_one!()
    |> case do
      nil -> nil
      %Attachment{holder_ref: holder_ref} -> holder_ref
    end
  end

  @doc """
  Writes each of `rows` whose holder has no attachment yet, whole, and
  answers how many it wrote; a holder already attached is left as it is.
  """
  @spec backfill([map()], keyword()) :: {:ok, non_neg_integer()} | {:error, term()}
  def backfill(rows, opts \\ [])
  def backfill([], _opts), do: {:ok, 0}

  def backfill(rows, opts) do
    opts = owner_opts(opts)
    refs = Enum.map(rows, & &1.holder_ref)

    with {:ok, held} <- held_refs(refs, opts) do
      rows
      |> Enum.reject(&MapSet.member?(held, &1.holder_ref))
      |> Ash.bulk_create(
        Attachment,
        :backfill,
        Keyword.merge(opts, return_errors?: true, stop_on_error?: true)
      )
      |> case do
        %Ash.BulkResult{status: :success} -> {:ok, length(rows) - MapSet.size(held)}
        %Ash.BulkResult{errors: errors} -> {:error, errors}
      end
    end
  end

  defp held_refs(refs, opts) do
    Attachment
    |> Ash.Query.filter(holder_ref in ^refs)
    |> Ash.Query.select([:holder_ref])
    |> Ash.read(opts)
    |> case do
      {:ok, attachments} -> {:ok, MapSet.new(attachments, & &1.holder_ref)}
      error -> error
    end
  end

  @doc "Makes `holder_ref`'s pending release retry due now."
  @spec expire_release_retry(holder_ref()) :: result()
  def expire_release_retry(holder_ref) do
    update(holder_ref, :expire_release_retry, %{}, authorize?: false)
  end

  @doc "Unwraps an `{:ok, value}`, raising on an error."
  @spec bang!({:ok, value} | {:error, term()}) :: value when value: term()
  def bang!({:ok, value}), do: value
  def bang!({:error, error}), do: raise(Ash.Error.to_error_class(error))

  defp owner_opts(opts) do
    case Keyword.pop(opts, :scope) do
      {nil, opts} -> opts
      {scope, opts} -> Keyword.put(opts, :actor, Actor.build(scope))
    end
  end

  defp update(holder_ref, action, params, opts) do
    opts = owner_opts(opts)

    case attachment(holder_ref, opts) do
      {:ok, nil} ->
        {:error,
         Ash.Error.Query.NotFound.exception(
           resource: Attachment,
           primary_key: %{holder_ref: holder_ref}
         )}

      {:ok, attachment} ->
        do_update(attachment, action, params, opts)

      error ->
        error
    end
  end

  defp do_update(attachment, action, params, opts) do
    attachment
    |> Ash.Changeset.for_update(action, params, opts)
    |> Ash.update()
  end

  defp attr(attrs, key), do: Map.get(attrs, key, Map.get(attrs, Atom.to_string(key)))

  defp take(attrs, keys) do
    for key <- keys,
        Map.has_key?(attrs, key) or Map.has_key?(attrs, Atom.to_string(key)),
        into: %{},
        do: {key, attr(attrs, key)}
  end
end
