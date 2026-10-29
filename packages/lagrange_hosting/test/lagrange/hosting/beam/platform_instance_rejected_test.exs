defmodule Lagrange.Hosting.Beam.PlatformInstanceRejectedTest do
  @moduledoc """
  The platform's own instance is never a gateway.

  ## What is actually at stake

  A gateway is a host that runs tenant code. `005` confines that code with an OS
  boundary — cgroups, namespaces, a dropped uid — but confinement is relative to
  the machine it runs on. Registering the platform's own node as a gateway would
  place tenant code on the instance holding the platform's distribution cookie,
  its database connections, and its secrets. Every other guarantee in `002` and
  `005` is stated on the assumption that this does not happen.

  ## Why registration is the place to test it

  `SC-010` is a claim about every moment — "no tenant code has *ever* run on a
  platform instance" — not about startup. A check that runs once at boot is
  satisfied by a system that registers the platform as a gateway an hour later,
  which is exactly what a rejoining node or a manual operation would do. So the
  assertion here is that the *action* refuses, and that no amount of retrying,
  or arriving by a different path, gets a platform node into the table.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.Beam.Gateway

  require Ash.Query

  defp register(node_name) do
    Gateway
    |> Ash.Changeset.for_create(
      :register,
      %{
        node_name: node_name,
        max_sandboxes: 10,
        memory_total_mb: 8192,
        hardening_available: true
      },
      authorize?: false
    )
    |> Ash.create()
  end

  describe "the platform's own node" do
    @tag subject: "Lagrange.Hosting.Beam.Gateway/refused-registration"
    test "is refused registration" do
      assert {:error, %Ash.Error.Invalid{} = error} = register(Atom.to_string(Node.self()))

      assert Exception.message(error) =~ "platform's own instance",
             """
             registration was refused, but not for this reason.

             A refusal that happens to come from some other validation would stop
             passing the moment that validation changed, and SC-010 would silently
             lose its enforcement.
             """
    end

    @tag subject: "Lagrange.Hosting.Beam.Gateway/refused-however-many-times-attempted"
    test "is refused however many times it is attempted" do
      # A retry loop is the realistic shape of this mistake: a node that believes
      # it should be a gateway will keep saying so. The refusal must be a
      # property of the action rather than of a one-shot guard.
      for _ <- 1..3 do
        assert {:error, _} = register(Atom.to_string(Node.self()))
      end

      assert [] = platform_gateways()
    end

    @tag subject: "Lagrange.Hosting.Beam.Gateway/leaves-row-behind-so-placement-can-target"
    test "leaves no row behind, so no placement can target it" do
      _ = register(Atom.to_string(Node.self()))

      assert [] = platform_gateways(),
             "a gateway row exists for the platform node, so a placement could select it"
    end
  end

  describe "an ordinary gateway node" do
    @tag subject:
           "Lagrange.Hosting.Beam.Gateway/registers-normally-so-rejection-above-specific-rather"
    test "registers normally, so the rejection above is specific rather than blanket" do
      # Without this control the tests above would pass against a `register`
      # action that rejected everything -- including a change that broke gateway
      # registration entirely.
      name = "gw-#{System.unique_integer([:positive])}@10.0.0.5"

      assert {:ok, gateway} = register(name)
      assert gateway.node_name == name
      assert gateway.status == :joining
    end
  end

  defp platform_gateways do
    self_name = Atom.to_string(Node.self())

    Gateway
    |> Ash.Query.filter(node_name == ^self_name)
    |> Ash.read!(authorize?: false)
  end
end
