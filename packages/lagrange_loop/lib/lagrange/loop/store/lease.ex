defmodule Lagrange.Loop.Store.Lease do
  @moduledoc """
  The key a live loop holds on one change of a repository
  (`coding-loop/FR-293`): one row per change, unique, taken in the
  transaction that records the loop and given back in the one that ends it.
  """
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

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
      accept([:repo_root, :change, :loop_id, :holder])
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
