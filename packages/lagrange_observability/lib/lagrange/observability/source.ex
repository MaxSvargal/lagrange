defmodule Lagrange.Observability.Source do
  @moduledoc """
  A machine that reports to the platform (`observability/FR-024`): enrolled
  by the step that learns of it, writing with a token only its hash of is
  kept, `offline` once three of its intervals pass with no batch.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Observability,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  require Ash.Query

  @missed_intervals 3

  postgres do
    table("observability_sources")
  end

  policies do
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "a machine of the platform's operators, written by its own token, never read by a tenant"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :name, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :kind, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:server, :workstation, :loop_host, :orchestrator])
    end

    attribute :owner, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :token_hash, :string do
      allow_nil?(false)
      public?(false)
      sensitive?(true)
    end

    attribute :interval_seconds, :integer do
      allow_nil?(false)
      public?(true)
      default(10)
      constraints(min: 1)
    end

    attribute(:last_received_at, :utc_datetime_usec, public?: true)

    attribute :dropped_attributes, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
    end

    attribute :unnamed_metrics, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
    end

    attribute(:revoked_at, :utc_datetime_usec, public?: true)

    timestamps()
  end

  actions do
    read :read do
      description("Every source; operators only.")
      primary?(true)
    end

    create :enroll do
      description(
        "Enrolls a machine under a new write-only token, returned once as the `token` metadata; an active machine keeps its token."
      )

      accept([:name, :kind, :owner, :interval_seconds])
      upsert?(true)
      upsert_identity(:unique_name)
      upsert_fields([:kind, :owner, :interval_seconds, :token_hash, :revoked_at, :updated_at])
      change(set_attribute(:revoked_at, nil))

      change(fn changeset, _context ->
        changeset
        |> Ash.Changeset.before_action(&token/1)
        |> Ash.Changeset.after_action(fn changeset, source ->
          {:ok, Ash.Resource.put_metadata(source, :token, changeset.context[:token])}
        end)
      end)
    end

    update :revoke do
      description("Refuses the source's token from now on.")
      accept([])
      change(set_attribute(:revoked_at, &DateTime.utc_now/0))
    end

    update :received do
      description(
        "Records the time of the source's latest batch and adds its dropped attributes and unnamed metrics."
      )

      accept([:last_received_at])
      argument(:dropped, :integer, default: 0)
      argument(:unnamed, :integer, default: 0)
      change(atomic_update(:dropped_attributes, expr(dropped_attributes + ^arg(:dropped))))
      change(atomic_update(:unnamed_metrics, expr(unnamed_metrics + ^arg(:unnamed))))
    end
  end

  identities do
    identity(:unique_name, [:name])
    identity(:unique_token, [:token_hash])
  end

  @doc "The stored form of `token`."
  @spec hash(String.t()) :: String.t()
  def hash(token), do: :sha256 |> :crypto.hash(token) |> Base.encode16(case: :lower)

  defp token(changeset) do
    name = Ash.Changeset.get_attribute(changeset, :name)

    __MODULE__
    |> Ash.Query.filter(name == ^name and is_nil(revoked_at))
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, %__MODULE__{token_hash: kept}} ->
        Ash.Changeset.force_change_attribute(changeset, :token_hash, kept)

      _new_or_revoked ->
        token = 32 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

        changeset
        |> Ash.Changeset.force_change_attribute(:token_hash, hash(token))
        |> Ash.Changeset.put_context(:token, token)
    end
  end

  @doc "`:online` until three intervals pass after its last batch at `now`, then `:offline`."
  @spec status(t(), DateTime.t()) :: :online | :offline
  def status(%__MODULE__{last_received_at: nil}, _now), do: :offline

  def status(%__MODULE__{last_received_at: last, interval_seconds: interval}, now) do
    if DateTime.diff(now, last, :millisecond) > @missed_intervals * interval * 1000,
      do: :offline,
      else: :online
  end
end
