defmodule Lagrange.Engine.Profiles.Changes.Version do
  @moduledoc """
  Numbers, digests and attributes one versioned configuration row:
  `Profiles.Layer`, `Lagrange.ModelAccess.Tier` and `Lagrange.ModelAccess.PlanCap`,
  and any row of the same shape.

  Options:

    * `key` -- the attributes naming one versioned thing, e.g.
      `[:subject, :scope_kind, :scope_key]`; a `nil` matches `nil`;
    * `content` -- the attributes the `digest` covers.

  On the publish:

    * `version` is one above the newest row with the same key, read in the
      write's transaction under the write's tenant, so a multitenant row is
      numbered per tenant; the resource's unique identity refuses a
      concurrent twin;
    * `digest` is `Lagrange.Engine.Digest.canonical/1` of the content;
    * `author_id` is the operator acting, when the caller named none;
    * the `note` is the audit reason `Lagrange.Resource.Changes.Audit` reads,
      and the entry's metadata names the version and what it rolled back
      from.
  """
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Engine.Digest

  @impl true
  def init(opts) do
    if is_list(opts[:key]) and is_list(opts[:content]),
      do: {:ok, opts},
      else: {:error, "Version needs `key:` and `content:` attribute lists"}
  end

  @impl true
  def change(changeset, opts, context) do
    changeset
    |> author(context.actor)
    |> reason()
    |> Ash.Changeset.before_action(&number(&1, opts))
  end

  defp author(changeset, actor) do
    if not Lagrange.Resource.operator?(actor) or
         Ash.Changeset.get_attribute(changeset, :author_id),
       do: changeset,
       else: Ash.Changeset.force_change_attribute(changeset, :author_id, actor.id)
  end

  defp reason(changeset) do
    case {changeset.context[:operator_reason], Ash.Changeset.get_attribute(changeset, :note)} do
      {nil, note} when is_binary(note) ->
        Ash.Changeset.set_context(changeset, %{operator_reason: note})

      _given ->
        changeset
    end
  end

  defp number(changeset, opts) do
    previous =
      opts[:key]
      |> Enum.reduce(
        Ash.Query.set_tenant(Ash.Query.new(changeset.resource), changeset.tenant),
        fn field, query ->
          case Ash.Changeset.get_attribute(changeset, field) do
            nil -> Ash.Query.filter(query, is_nil(^Ash.Expr.ref(field)))
            value -> Ash.Query.filter(query, ^Ash.Expr.ref(field) == ^value)
          end
        end
      )
      |> Ash.max!(:version, authorize?: false)

    version = (previous || 0) + 1

    content =
      Map.new(opts[:content], &{&1, Ash.Changeset.get_attribute(changeset, &1)})

    changeset
    |> Ash.Changeset.force_change_attribute(:version, version)
    |> Ash.Changeset.force_change_attribute(:digest, Digest.canonical(content))
    |> Ash.Changeset.set_context(%{
      audit_metadata: %{
        "version" => version,
        "rolled_back_from" => Ash.Changeset.get_attribute(changeset, :rolled_back_from)
      }
    })
  end
end
