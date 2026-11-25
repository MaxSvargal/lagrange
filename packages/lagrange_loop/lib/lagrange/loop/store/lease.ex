defmodule Lagrange.Loop.Store.Lease do
  @moduledoc """
  The key a live loop holds on one change of a repository
  (`coding-loop/FR-293`): one row per change, unique, taken in the
  transaction that records the loop and given back in the one that ends it.
  """
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  require Ash.Query

  postgres do
    table("loop_leases")
    repo(Lagrange.Loop.Repo)
  end

  actions do
    read :read do
      primary?(true)
      description("Every lease on the machine.")
    end

    create :take do
      description("Takes the key of one change for a loop; a held change refuses it.")
      accept([:repo_root, :change, :loop_id, :holder, :expires_at])
      change(set_attribute(:renewed_at, &DateTime.utc_now/0))
    end

    update :renew do
      description(
        "Moves the expiry of a running loop's key; a key of another epoch is not renewed."
      )

      accept([:expires_at])
      change(set_attribute(:renewed_at, &DateTime.utc_now/0))
    end

    update :hand_over do
      description("Gives a key a new holder, epoch and expiry, as a park or a resume does.")
      accept([:holder, :epoch, :expires_at])
      change(set_attribute(:renewed_at, &DateTime.utc_now/0))
    end

    destroy :give_back do
      description("Gives a change's key back.")
      primary?(true)
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:repo_root, :string, allow_nil?: false, public?: true)
    attribute(:change, :string, allow_nil?: false, public?: true)
    attribute(:loop_id, :uuid, allow_nil?: false, public?: true)
    attribute(:holder, :string, allow_nil?: false, public?: true)
    attribute(:epoch, :integer, allow_nil?: false, default: 1, public?: true)
    attribute(:renewed_at, :utc_datetime_usec, allow_nil?: false, public?: true)
    attribute(:expires_at, :utc_datetime_usec, public?: true)
  end

  identities do
    identity(:one_live_loop_per_change, [:repo_root, :change])
  end

  @doc """
  Renews the keys of `loop_id` at `epoch` to expire `seconds` from now
  (`coding-loop/FR-301`); the number renewed, 0 once the loop was reaped.
  """
  @spec renew(String.t(), pos_integer(), pos_integer()) :: non_neg_integer()
  def renew(loop_id, epoch, seconds) do
    expires = DateTime.add(DateTime.utc_now(), seconds)

    __MODULE__
    |> Ash.Query.filter(loop_id == ^loop_id and epoch == ^epoch)
    |> Ash.bulk_update!(:renew, %{expires_at: expires},
      strategy: [:atomic, :stream],
      return_errors?: true,
      return_records?: true
    )
    |> Map.get(:records)
    |> length()
  end

  @doc "Seconds a running loop's key lives without a renewal, before the loop's own `stale_after:`."
  @spec stale_after() :: pos_integer()
  def stale_after, do: 300

  @doc "This process as a lease holder: host, boot id and OS process id."
  @spec holder() :: String.t()
  def holder do
    {:ok, host} = :inet.gethostname()

    boot =
      case File.read("/proc/sys/kernel/random/boot_id") do
        {:ok, id} -> String.trim(id)
        {:error, _} -> "unknown"
      end

    "#{host}/#{boot}/#{System.pid()}"
  end
end
