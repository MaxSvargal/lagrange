defmodule Lagrange.Hosting.Beam.Gateway.Validations.NotPlatformInstance do
  @moduledoc """
  Refuses to register the platform's own instance as a gateway.

  ## Why this is a validation and not a startup check

  `SC-010` asks for "no tenant code has ever run on a platform instance",
  which is a claim about every moment rather than about boot. A script that
  checks once at startup cannot make it: a gateway registered an hour later, by
  a rejoining node or an operator, bypasses it entirely.

  Putting the check in the action means every path to a `Gateway` row passes
  through it, including paths written later by someone who has not read this.

  ## What "the platform's own instance" means

  `Node.self/0` and everything currently connected to it. A sandbox is confined
  by the OS boundary `005` builds; a *gateway* is a host that runs sandboxes, and
  naming the platform as one would put tenant code on the node holding the
  platform's own cookie, database connections, and secrets — the single failure
  that `002`'s tenant isolation and `005`'s process isolation both assume cannot
  happen.

  Connected nodes are included because the platform is a cluster, not one
  machine: registering a peer as a gateway is the same mistake made one hop away.

  ⚠️ A node that is *not* currently connected cannot be recognised here, so
  this check is necessary but not sufficient: the deployment must not hand
  gateway credentials to platform instances in the first place.
  """
  use Ash.Resource.Validation

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def validate(changeset, _opts, _context) do
    node_name = Ash.Changeset.get_attribute(changeset, :node_name)

    if platform_node?(node_name) do
      {:error,
       field: :node_name,
       message:
         "cannot register the platform's own instance as a sandbox gateway " <>
           "(005 FR-012, SC-010): tenant code would run beside the platform's " <>
           "cookie, database connections, and secrets"}
    else
      :ok
    end
  end

  # Compared as strings: `node_name` is stored as one, and
  # `String.to_atom/1` on an attacker-influenced value would leak atoms.
  defp platform_node?(nil), do: false

  defp platform_node?(node_name) do
    node_name in platform_nodes()
  end

  defp platform_nodes do
    [Node.self() | Node.list()] |> Enum.map(&Atom.to_string/1)
  end
end
