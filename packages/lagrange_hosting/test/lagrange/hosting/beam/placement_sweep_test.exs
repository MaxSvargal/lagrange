defmodule Lagrange.Hosting.Beam.PlacementSweepTest do
  @moduledoc "A placement whose holder is gone gives its room back (`sandbox/FR-307` to `FR-309`)."
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]
  import LagrangeTestKit.Events, only: [assert_event: 3]

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Reconcile
  alias Lagrange.Hosting.SandboxRecord

  require Ash.Query

  defmodule PlacedMechanism do
  end

  defmodule UnplacedMechanism do
  end

  defmodule Raising do
    def list_running, do: raise(BadBooleanError, term: nil, operator: :or)
  end

  setup do
    with_config(:lagrange_hosting, [
      {Placements, mechanisms: [PlacedMechanism], admission_wait_ms: 0}
    ])

    :ok
  end

  defp gateway(memory_total_mb \\ 4096) do
    Gateway
    |> Ash.Changeset.for_create(
      :register,
      %{
        node_name: "gw-#{System.unique_integer([:positive])}",
        max_sandboxes: 10,
        memory_total_mb: memory_total_mb,
        hardening_available: true
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
    |> Ash.update!()
  end

  defp place(gateway, sandbox_id, memory_mb) do
    Gateway
    |> Ash.get!(gateway.id, authorize?: false)
    |> Ash.Changeset.for_update(:reserve_memory, %{memory_mb: memory_mb}, authorize?: false)
    |> Ash.update!()

    Placement
    |> Ash.Changeset.for_create(
      :place,
      %{
        sandbox_id: sandbox_id,
        gateway_id: gateway.id,
        cookie_ref: "peer:stdio",
        memory_mb: memory_mb
      },
      authorize?: false
    )
    |> Ash.create!()
  end

  defp record(state) do
    running =
      SandboxRecord
      |> Ash.Changeset.for_create(
        :provision,
        %{
          id: Ash.UUID.generate(),
          owner_ref: "owner-#{System.unique_integer([:positive])}",
          environment_ref: Ash.UUID.generate(),
          template_ref: "sweep-template",
          mechanism: :elixir
        },
        authorize?: false
      )
      |> Ash.create!()
      |> Ash.update!(%{mechanism_ref: "ref", address: "127.0.0.1:1"},
        action: :mark_running,
        authorize?: false
      )

    case state do
      :running ->
        running

      :failed ->
        Ash.update!(running, %{reason: :mechanism_error, detail: "gone"},
          action: :mark_failed,
          authorize?: false
        )

      :stopped ->
        Ash.update!(running, %{}, action: :mark_stopped, authorize?: false)
    end
  end

  defp age(placement, ms) do
    repo = Lagrange.Config.get_env(:lagrange_kernel, :repo)

    repo.query!("UPDATE hosting_beam_placements SET updated_at = $1 WHERE id = $2", [
      DateTime.add(DateTime.utc_now(), -ms, :millisecond),
      Ecto.UUID.dump!(placement.id)
    ])
  end

  defp active?(placement), do: Ash.get!(Placement, placement.id, authorize?: false).active
  defp reserved(gateway), do: Ash.get!(Gateway, gateway.id, authorize?: false).memory_reserved_mb

  defp browser(memory_limit_mb) do
    %ExSandbox.Sandbox{
      id: Ash.UUID.generate(),
      owner_ref: "browser",
      template_ref: "browser",
      memory_limit_mb: memory_limit_mb
    }
  end

  @tag scenario: "sandbox/FR-307/S1"
  test "a failed record's placement is released and its memory returned" do
    gateway = gateway()
    placement = place(gateway, record(:failed).id, 768)

    capture_log(fn -> assert Placements.release_dead() == 1 end)

    refute active?(placement)
    assert reserved(gateway) == 0
  end

  @tag scenario: "sandbox/FR-307/S2"
  test "a run whose holder stopped renewing is released after the lease" do
    gateway = gateway()
    placement = place(gateway, Ash.UUID.generate(), 1536)
    age(placement, :timer.minutes(5))

    capture_log(fn -> Placements.release_dead() end)

    refute active?(placement)
    assert reserved(gateway) == 0
  end

  @tag scenario: "sandbox/FR-307/S3"
  test "a live run's holder renews its lease, and a live record keeps its placement" do
    with_config(:lagrange_hosting, [
      {Placements, mechanisms: [PlacedMechanism], admission_wait_ms: 0, lease_ttl_ms: 300}
    ])

    gateway = gateway()
    live = place(gateway, record(:running).id, 512)
    sandbox = browser(1024)

    LagrangeTestKit.Events.listen([:lagrange, :hosting, :placement, :renewed])
    assert {:ok, holder} = Placements.admit(PlacedMechanism, sandbox)

    Placement
    |> Ash.Query.filter(sandbox_id == ^sandbox.id)
    |> Ash.read_one!(authorize?: false)
    |> age(:timer.minutes(5))

    id = sandbox.id
    assert_event([:lagrange, :hosting, :placement, :renewed], %{sandbox_id: ^id}, 1_000)
    assert Placements.release_dead() == 0
    assert active?(live)

    [run] =
      Placement
      |> Ash.Query.filter(sandbox_id == ^sandbox.id and active == true)
      |> Ash.read!(authorize?: false)

    assert run.active
    assert :ok = Placements.discharge(holder)
  end

  @tag scenario: "sandbox/FR-307/S4"
  test "a placement made under a placed mechanism is released when none is placed any more" do
    with_config(:lagrange_hosting, [{Placements, mechanisms: [PlacedMechanism]}])
    gateway = gateway()
    on_boot = place(gateway, record(:stopped).id, 768)
    on_release = place(gateway, record(:running).id, 256)

    with_config(:lagrange_hosting, [{Placements, mechanisms: []}])

    capture_log(fn -> assert :ok = Placements.register_local() end)
    assert :ok = Placements.release(UnplacedMechanism, on_release.sandbox_id, 256)

    refute active?(on_boot)
    refute active?(on_release)
    assert reserved(gateway) == 0
  end

  @tag scenario: "sandbox/FR-307/S5"
  test "a gateway-launched sandbox keeps its placement across a platform boot" do
    gateway = gateway()
    placement = place(gateway, record(:running).id, 768)

    with_config(:lagrange_hosting, [{Placements, mechanisms: []}])
    assert :ok = Placements.register_local()

    assert active?(placement)
    assert reserved(gateway) == 768
  end

  @tag scenario: "sandbox/FR-307/S6"
  test "reconciliation releases dead placements even when a mechanism raises" do
    gateway = gateway()
    placement = place(gateway, record(:failed).id, 768)

    capture_log(fn ->
      assert_raise BadBooleanError, fn ->
        Reconcile.reconcile_sandboxes(mechanisms: [{:elixir, Raising}])
      end
    end)

    refute active?(placement)
  end

  @tag scenario: "sandbox/FR-308/S1"
  test "a run refused only because of a dead run's room is placed without waiting" do
    with_config(:lagrange_hosting, [
      {Placements, mechanisms: [PlacedMechanism], admission_wait_ms: 0, local_memory_mb: 2048}
    ])

    gateway = gateway(2048)
    dead = place(gateway, Ash.UUID.generate(), 1536)
    age(dead, :timer.minutes(5))

    capture_log(fn ->
      assert {:ok, holder} = Placements.admit(PlacedMechanism, browser(1536))
      assert :ok = Placements.discharge(holder)
    end)

    refute active?(dead)
  end

  @tag scenario: "sandbox/FR-308/S2"
  test "a refusal names the gateway and what holds it" do
    gateway = gateway(2048)
    place(gateway, record(:running).id, 1536)

    log =
      capture_log(fn ->
        assert {:error, :no_capacity} = Placements.admit(PlacedMechanism, browser(1536))
      end)

    assert log =~ "no room for"
    assert log =~ "(1536MB) on gateway #{gateway.node_name}"
    assert log =~ "1 active placements hold 1536MB of 2048MB"
    assert log =~ "the oldest placed 20"
  end

  @tag criterion: "sandbox/FR-310/S1"
  test "a caller's own wait bounds the admission, over the configured one" do
    with_config(:lagrange_hosting, [
      {Placements, mechanisms: [PlacedMechanism], admission_wait_ms: :timer.minutes(15)}
    ])

    gateway = gateway(2048)
    place(gateway, record(:running).id, 1536)

    # the configured 15 minutes are past the test timeout: a call that used
    # them ends the test there
    log =
      capture_log(fn ->
        assert {:error, :no_capacity} =
                 Placements.admit(PlacedMechanism, browser(1536), wait_ms: 0)

        {waited_us, refused} =
          :timer.tc(fn -> Placements.admit(PlacedMechanism, browser(1536), wait_ms: 600) end)

        assert {:error, :no_capacity} = refused
        assert waited_us >= 600_000
      end)

    # the log is the node's, so another test's gateway is told apart by name
    refusal = ~r/no room for \S+ \(1536MB\) on gateway #{Regex.escape(gateway.node_name)}:/
    assert length(Regex.scan(refusal, log)) == 2, log
  end

  @tag scenario: "sandbox/FR-309/S1"
  test "reconciliation sets a drifted gateway's reservation to its placements' sum" do
    gateway = gateway(5200)
    place(gateway, record(:running).id, 1536)

    Gateway
    |> Ash.get!(gateway.id, authorize?: false)
    |> Ash.Changeset.for_update(:reserve_memory, %{memory_mb: 2292}, authorize?: false)
    |> Ash.update!()

    log = capture_log(fn -> Reconcile.reconcile_sandboxes(mechanisms: []) end)

    assert reserved(gateway) == 1536
    assert log =~ "reserved 3828MB while its placements hold 1536MB; corrected by 2292MB"
  end
end
