defmodule Lagrange.Hosting.Beam.Gateway.Validations.NotPlatformInstance do
  @moduledoc """
  Refuses to register the platform's own instance as a gateway.

  `SC-010` holds at every moment, not only at boot, so this is an action validation
  every path to a `Gateway` row passes through. "The platform's own instance" is
  `Node.self/0` and every node connected to it.

  ⚠️ A node not currently connected cannot be recognised here: the deployment must not
  hand gateway credentials to platform instances.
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
