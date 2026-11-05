defmodule Lagrange.Hosting.NetworkGrant do
  @moduledoc """
  One destination a project's application may reach beyond the platform's
  defaults.

  ## The environment row keeps the defaults; grants live here

  `Environment.network_allowlist` is written once, at creation, and
  `AshSandbox` refuses to change it while a sandbox is live. Grants are a
  separate row per destination, and `Lagrange.Hosting.Egress.allowed_for/1`
  composes the two at every start. Nothing here writes the environment row, so
  the library's live-row refusal stays intact.

  ## Validated by the library's own parser

  `:grant` runs `ExSandbox.Egress.Allowlist.parse/2` on the one entry it is
  creating, with the host's aliases from `HostAliases.detect/0`, the same call
  `Lagrange.Hosting.Provision` makes at start. The two cannot disagree about a
  destination, and a refused one comes back with the library's class and
  sentence ("names the cloud instance-metadata endpoint ... (:cloud_metadata)")
  rather than being accepted here and failing the next provision.

  ## Who may create and remove which grant

  - `:person` grants are created and revoked by the project's owner, through
    `Lagrange.Hosting.OwnerCheck`, with the owner copied off the project.
  - `:build` and `:agent` grants are the platform's: created with no actor. An
    actor-bearing `:grant` naming either source is refused, and an actor-bearing
    `:revoke` refuses a `:build` grant.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  alias Lagrange.Hosting.ApplicationSecret.Changes.OwnFromProject
  alias Lagrange.Hosting.NetworkGrant.Changes
  alias Lagrange.Hosting.ReservedAddress
  alias ExSandbox.Egress.Allowlist
  alias ExSandbox.Egress.HostAliases

  postgres do
    table("hosting_network_grants")

    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_network_grants_owner_ref_id_index",
        concurrently: true
      )
    end
  end

  policies do
    policy always() do
      authorize_if(Lagrange.Hosting.OwnerCheck)
    end

    # A person grants only as a person. `:build` and `:agent` rows are written
    # by the platform with `authorize?: false`, which skips this block.
    policy action(:grant) do
      forbid_unless(expr(source == :person))
      authorize_if(always())
    end

    policy action(:revoke) do
      forbid_if(expr(source == :build))
      authorize_if(always())
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:owner_ref)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :owner_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :project_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    # `:public` is every public host; host and port are nil.
    attribute :kind, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:host, :public])
    end

    attribute :host, :string do
      public?(true)
    end

    # nil is every port.
    attribute :port, :integer do
      public?(true)
      constraints(min: 1, max: 65_535)
    end

    attribute :source, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:build, :agent, :person])
    end

    attribute :granted_by, :string do
      public?(true)
    end
  end

  actions do
    read :read do
      description("The owner's network grants, every project.")
      primary?(true)
    end

    create :grant do
      description("""
      Lets one project's application reach a host (on one port, or every port
      when `port` is nil), or with `kind: :public` every public host. Refused,
      with the library's class, for loopback, private, link-local,
      cloud-metadata and host-alias destinations, and with
      `Lagrange.Hosting.ReservedAddress`'s for the address classes it adds. Granting what the project
      already holds returns the existing grant.
      """)

      accept([:kind, :host, :port, :source, :granted_by])
      upsert?(true)
      upsert_identity(:unique_destination)
      upsert_fields([])

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      change(set_attribute(:project_ref, arg(:project_ref)))
      change(OwnFromProject)
      validate(&__MODULE__.validate_destination/2)
      change(Changes.ApplyLive)
    end

    destroy :revoke do
      description("""
      Removes a grant. A `:build` grant is refused to every actor: the
      catalog item that declares it owns it.
      """)

      change(Changes.ApplyLive)
    end

    read :for_project do
      description("One project's grants, oldest first.")

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_ref == ^arg(:project_ref)))
      prepare(build(sort: [id: :asc]))
    end
  end

  identities do
    # ⚠️ `nils_distinct?: false`: a `:public` grant has nil host and port, and
    # a host granted for every port has a nil port. Without it Postgres treats
    # each as distinct from the last and the upsert never finds its row.
    identity(:unique_destination, [:project_ref, :kind, :host, :port], nils_distinct?: false)
  end

  @doc """
  The grant as an `ExSandbox.Egress.Allowlist` entry: `"host:443"`,
  `"host:*"` for every port, or `:public`.
  """
  @spec entry(%{kind: :host | :public, host: String.t() | nil, port: pos_integer() | nil}) ::
          String.t() | :public
  def entry(%{kind: :public}), do: :public
  def entry(%{kind: :host, host: host, port: nil}), do: host <> ":*"
  def entry(%{kind: :host, host: host, port: port}), do: "#{host}:#{port}"

  @doc false
  def validate_destination(changeset, _context) do
    kind = Ash.Changeset.get_attribute(changeset, :kind)
    host = Ash.Changeset.get_attribute(changeset, :host)
    port = Ash.Changeset.get_attribute(changeset, :port)

    case {kind, host, port} do
      {:public, nil, nil} ->
        parse(:public)

      {:public, _host, _port} ->
        {:error, field: :host, message: "a grant of every public host names no host or port"}

      {:host, host, _port} when host in [nil, ""] ->
        {:error, field: :host, message: "name the host to grant"}

      {:host, host, _port} ->
        case ReservedAddress.class(host) do
          nil -> parse(entry(%{kind: kind, host: host, port: port}))
          class -> {:error, field: :host, message: ReservedAddress.describe(class)}
        end

      _other ->
        :ok
    end
  end

  defp parse(entry) do
    case Allowlist.parse([entry], HostAliases.detect()) do
      {:ok, _parsed} -> :ok
      {:error, refusal} -> {:error, field: :host, message: Allowlist.describe(refusal)}
    end
  end
end
