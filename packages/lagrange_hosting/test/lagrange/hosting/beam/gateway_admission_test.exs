defmodule Lagrange.Hosting.Beam.GatewayAdmissionTest do
  @moduledoc """
  A gateway that cannot enforce confinement never becomes available and never
  receives a placement (005 T018, Principle II).

  ## Why the flag is an admission gate rather than a diagnostic

  `hardening_available` records whether the host's kernel can actually enforce
  cgroups, privilege separation, and namespaces. A gateway reporting `false`
  can still run Elixir perfectly well — it launches sandboxes, they serve
  requests, and nothing looks wrong. What it cannot do is confine them.

  So a misconfigured production host is **indistinguishable from a healthy
  one** until an isolation test fails, or until nobody notices. The flag is the
  data-model expression of "refuse rather than degrade": the gateway is barred
  from admission rather than allowed in with a warning.

  A warning would be the wrong shape here. Warnings are read after an incident;
  this has to prevent one.
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  # guards: sandbox requirement: admission keeps the gate that is not about state

  alias Lagrange.Hosting.Beam.Admission
  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Links
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.Placements

  require Ash.Query

  defmodule NoUserNamespaces do
    @behaviour Lagrange.Hosting.Beam.Admission

    @impl true
    def failed_groups(_gateway), do: {:ok, ["filesystem_confinement", "network_restriction"]}
  end

  defmodule Conforming do
    @behaviour Lagrange.Hosting.Beam.Admission

    @impl true
    def failed_groups(_gateway), do: {:ok, []}
  end

  defmodule PlacedMechanism do
  end

  defp gateway(overrides \\ %{}) do
    attrs =
      Map.merge(
        %{
          node_name: "gw-#{System.unique_integer([:positive])}@host",
          max_sandboxes: 10,
          memory_total_mb: 8192,
          hardening_available: true
        },
        overrides
      )

    Gateway
    |> Ash.Changeset.for_create(:register, attrs, authorize?: false)
    |> Ash.create!(authorize?: false)
  end

  describe "admission (R9)" do
    @tag subject: "Lagrange.Hosting.Beam.Gateway/gateway-registers-joining-available"
    test "a gateway registers as joining, not available" do
      # Registration is discovery, not admission. A gateway that arrived as
      # `available` would receive placements before its probe had run.
      assert gateway().status == :joining
    end

    @tag subject: "Lagrange.Hosting.Beam.Gateway/hardened-gateway-can-become-available"
    test "a hardened gateway can become available" do
      # The positive control. Without it, every assertion below is satisfied by
      # a state machine that admits nothing, which would also be "secure".
      record = gateway(%{hardening_available: true})

      assert {:ok, available} =
               record
               |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
               |> Ash.update(authorize?: false)

      assert available.status == :available
    end

    @tag subject: "Lagrange.Hosting.Beam.Gateway/unhardened-gateway-cannot-become-available"
    test "an unhardened gateway cannot become available" do
      # THE test. This is what stands between a misconfigured host and a fleet
      # of unconfined tenant sandboxes.
      record = gateway(%{hardening_available: false})

      assert {:error, _} =
               record
               |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
               |> Ash.update(authorize?: false),
             """
             A gateway with `hardening_available: false` reached `available`.

             It will now receive placements and host sandboxes with no cgroup
             caps, no privilege separation, and no namespace confinement --
             indistinguishable from a healthy gateway until an isolation test
             fails (R9, Principle II).
             """
    end

    @tag subject: "Lagrange.Hosting.Beam.Gateway/unhardened-gateway-selectable-placement"
    test "an unhardened gateway is not selectable for placement" do
      # Asserted on the selection query rather than only on the state machine:
      # a second path to placement that skipped `mark_available` would pass the
      # test above and still place sandboxes on an unconfined host.
      unhardened = gateway(%{hardening_available: false})
      hardened = gateway(%{hardening_available: true})

      {:ok, _} =
        hardened
        |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
        |> Ash.update(authorize?: false)

      selectable =
        Gateway
        |> Ash.Query.filter(status == :available)
        |> Ash.read!(authorize?: false)
        |> Enum.map(& &1.id)

      refute unhardened.id in selectable
      assert hardened.id in selectable
    end
  end

  describe "admission by the gateway's own conformance run (FR-280)" do
    setup do
      with_config(:lagrange_hosting, [{Placements, mechanisms: [PlacedMechanism]}])
    end

    defp remote(conformance) do
      with_config(:lagrange_hosting, [{Admission, conformance: conformance}])

      Admission.register(%{
        node_name: "gw-#{System.unique_integer([:positive])}",
        launch_target: "acme-gw@10.77.0.2",
        max_sandboxes: 10,
        memory_total_mb: 65_536
      })
    end

    defp sandbox(id) do
      struct!(ExSandbox.Sandbox, id: id, owner_ref: "o", template_ref: "t", memory_limit_mb: 128)
    end

    test "a host that cannot confine is not admitted" do
      first = gateway(%{memory_total_mb: 1024}) |> mark_available!()

      assert {:error, {:conformance_failed, failed}} = remote(NoUserNamespaces)
      assert "filesystem_confinement" in failed

      refused = Ash.read_one!(Ash.Query.filter(Gateway, id != ^first.id), authorize?: false)
      assert %{status: :unavailable, hardening_available: false} = refused
      assert refused.unavailable_reason == :hardening_absent

      sandbox_id = Ash.UUID.generate()
      sandbox = sandbox(sandbox_id)
      assert {:ok, _placed} = Placements.place(PlacedMechanism, sandbox)

      assert [%{gateway_id: gateway_id}] =
               Placement
               |> Ash.Query.filter(sandbox_id == ^sandbox_id)
               |> Ash.read!(authorize?: false)

      assert gateway_id == first.id
    end

    @tag subject: "Lagrange.Hosting.Beam.Admission/conforming-host-admitted-placed-on"
    test "a host whose run passes is admitted, and placed on first once its link answers" do
      assert {:ok, %{status: :available, hardening_available: true} = admitted} =
               remote(Conforming)

      local = gateway(%{memory_total_mb: 1024}) |> mark_available!()
      gateway_client = ExSandbox.Mechanism.Gateway

      with_config(:lagrange_hosting, [
        {Placements, mechanisms: [gateway_client]},
        {Links, routing: true, ready: []}
      ])

      unlinked = Ash.UUID.generate()
      assert {:ok, _placed} = Placements.place(gateway_client, sandbox(unlinked))
      assert placed_gateway(unlinked) == local.id

      with_config(:lagrange_hosting, [{Links, routing: true, ready: [admitted.id]}])

      linked = Ash.UUID.generate()
      assert {:ok, _placed} = Placements.place(gateway_client, sandbox(linked))
      assert placed_gateway(linked) == admitted.id
    end

    test "an in-process sandbox is placed on the local gateway, never a remote one" do
      assert {:ok, admitted} = remote(Conforming)
      local = gateway(%{memory_total_mb: 1024}) |> mark_available!()
      with_config(:lagrange_hosting, [{Links, routing: true, ready: [admitted.id]}])

      id = Ash.UUID.generate()
      assert {:ok, _placed} = Placements.place(PlacedMechanism, sandbox(id))
      assert placed_gateway(id) == local.id
    end

    defp placed_gateway(sandbox_id) do
      Placement
      |> Ash.Query.filter(sandbox_id == ^sandbox_id and active == true)
      |> Ash.read_one!(authorize?: false)
      |> Map.fetch!(:gateway_id)
    end
  end

  describe "the status state machine (data-model.md)" do
    @tag subject: "Lagrange.Hosting.Beam.Gateway/draining-stops-new-placements-but-unavailable"
    test "draining stops new placements but is not unavailable" do
      # The two are distinct on purpose: a draining gateway still runs its
      # existing sandboxes to completion, while an unavailable one has had its
      # sandboxes marked failed. Collapsing them would either kill healthy
      # sandboxes or leave dead ones recorded as running.
      record = gateway() |> mark_available!()

      assert {:ok, draining} =
               record
               |> Ash.Changeset.for_update(:drain, %{}, authorize?: false)
               |> Ash.update(authorize?: false)

      assert draining.status == :draining
      refute draining.status == :unavailable
    end

    @tag subject: "Lagrange.Hosting.Beam.Gateway/gateway-never-became-available-cannot-drained"
    test "a gateway that never became available cannot be drained" do
      # `drain` declares `:available -> :draining` and nothing else. The
      # hand-rolled `validate attribute_equals(:status, :available)` this
      # change deleted was the only thing asserting that before; without a
      # test the from-set could be widened to `:*` and nothing would say so.
      assert {:error, %Ash.Error.Invalid{}} =
               gateway()
               |> Ash.Changeset.for_update(:drain, %{}, authorize?: false)
               |> Ash.update(authorize?: false)
    end

    @tag subject: "Lagrange.Hosting.Beam.Gateway/gateway-can-marked-unavailable-any-state"
    test "a gateway can be marked unavailable from any state" do
      # Heartbeat loss does not wait for a convenient state.
      for setup <- [&Function.identity/1, &mark_available!/1] do
        record = gateway() |> setup.()

        assert {:ok, unavailable} =
                 record
                 |> Ash.Changeset.for_update(:mark_unavailable, %{}, authorize?: false)
                 |> Ash.update(authorize?: false)

        assert unavailable.status == :unavailable
      end
    end
  end

  describe "a browser's reservation (sandbox/FR-322)" do
    setup do
      with_config(:lagrange_hosting, [{Placements, mechanisms: [PlacedMechanism]}])
    end

    @tag scenario: "sandbox/FR-322/S1/placed-with-measured-amount"
    test "a browser with readings is placed with its measured amount, not its cap" do
      gateway(%{memory_total_mb: 8192}) |> mark_available!()
      template = "browser-#{System.unique_integer([:positive])}"

      for _ <- 1..10 do
        Lagrange.Hosting.Beam.SandboxSample
        |> Ash.Changeset.for_create(
          :record,
          %{environment_id: Placements.template_key(template), peak_bytes: 600 * 1024 * 1024},
          authorize?: false
        )
        |> Ash.create!()
      end

      id = Ash.UUID.generate()

      browser =
        struct!(ExSandbox.Sandbox,
          id: id,
          owner_ref: "browser",
          template_ref: template,
          memory_limit_mb: 3072
        )

      assert {:ok, _placed} = Placements.place(PlacedMechanism, browser)

      assert [%{memory_mb: 750}] =
               Placement |> Ash.Query.filter(sandbox_id == ^id) |> Ash.read!(authorize?: false)
    end
  end

  defp mark_available!(record) do
    record
    |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
    |> Ash.update!(authorize?: false)
  end
end
