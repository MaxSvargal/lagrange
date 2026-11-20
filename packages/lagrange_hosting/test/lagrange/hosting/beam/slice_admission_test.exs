defmodule Lagrange.Hosting.Beam.SliceAdmissionTest do
  @moduledoc """
  A gateway's room is counted below its slice's throttle line, and a start
  waits while the slice or the host stalls on memory.
  """
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]
  # protects: room is counted below the slice's memory.high

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Beam.Slice
  alias Lagrange.Hosting.Workers.SampleGateways

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mib 1024 * 1024

  defmodule PlacedMechanism do
  end

  setup %{tmp_dir: tmp} do
    dir = Path.join(tmp, "slice")
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "memory.current"), "#{100 * @mib}\n")
    File.write!(Path.join(dir, "memory.max"), "#{5200 * @mib}\n")
    host = Path.join(tmp, "host-pressure")

    with_config(:lagrange_hosting, [
      {Slice, path: dir, host_pressure_path: host},
      {Placements, mechanisms: [PlacedMechanism], admission_wait_ms: 0, pressure_limit: nil}
    ])

    %{dir: dir, host: host}
  end

  defp high(dir, text), do: File.write!(Path.join(dir, "memory.high"), text)

  defp local_gateway(memory_total_mb) do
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

  defp reload(gateway), do: Ash.get!(Gateway, gateway.id, authorize?: false)

  defp browser(memory_limit_mb) do
    %ExSandbox.Sandbox{
      id: Ash.UUID.generate(),
      owner_ref: "browser",
      template_ref: "browser",
      memory_limit_mb: memory_limit_mb
    }
  end

  describe "the slice's throttle line" do
    test "memory.high below memory.max is the total", %{dir: dir} do
      high(dir, "#{4600 * @mib}\n")

      assert {:ok, %{cap_bytes: cap, high_bytes: high} = reading} =
               Slice.read(%{launch_target: nil, memory_total_mb: 0})

      assert cap == 5200 * @mib
      assert high == 4600 * @mib
      assert Slice.total_bytes(reading) == 4600 * @mib
    end

    test "a slice whose memory.high reads max, or has none, keeps memory.max", %{dir: dir} do
      assert {:ok, %{high_bytes: nil} = reading} =
               Slice.read(%{launch_target: nil, memory_total_mb: 0})

      assert Slice.total_bytes(reading) == 5200 * @mib

      high(dir, "max\n")
      assert {:ok, %{high_bytes: nil}} = Slice.read(%{launch_target: nil, memory_total_mb: 0})
    end

    test "a memory.high above memory.max leaves memory.max the total" do
      assert Slice.total_bytes(%{cap_bytes: 100, high_bytes: 200}) == 100
    end

    test "a launcher's sample without the third field keeps today's total" do
      gateway = %{memory_total_mb: 0}

      assert {:ok, %{cap_bytes: 5_000, high_bytes: nil} = reading} =
               Slice.parse("100", "5000", gateway)

      assert Slice.total_bytes(reading) == 5_000

      assert {:ok, %{cap_bytes: 5_000, high_bytes: 4_000}} =
               Slice.parse("100", "5000", "4000", gateway)
    end
  end

  describe "a gateway's total follows the throttle line" do
    test "a start past memory.high waits and places nothing", %{dir: dir} do
      high(dir, "#{4600 * @mib}\n")
      gateway = local_gateway(5200)

      :ok = SampleGateways.sample(gateway)
      assert reload(gateway).memory_total_mb == 4600

      reload(gateway)
      |> Ash.Changeset.for_update(:reserve_memory, %{memory_mb: 4400}, authorize?: false)
      |> Ash.update!()

      capture_log(fn ->
        assert {:error, :no_capacity} = Placements.admit(PlacedMechanism, browser(512))
      end)

      assert reload(gateway).memory_reserved_mb == 4400
    end
  end

  describe "a placement whose sandbox is still starting" do
    test "is skipped, and the round records the gateway" do
      gateway = local_gateway(5200)

      record =
        Lagrange.Hosting.SandboxRecord
        |> Ash.Changeset.for_create(
          :provision,
          %{
            id: Ash.UUID.generate(),
            owner_ref: "owner",
            environment_ref: Ash.UUID.generate(),
            template_ref: "starting",
            mechanism: :elixir,
            memory_limit_mb: 512
          },
          authorize?: false
        )
        |> Ash.create!()

      Lagrange.Hosting.Beam.Placement
      |> Ash.Changeset.for_create(
        :place,
        %{
          sandbox_id: record.id,
          gateway_id: gateway.id,
          cookie_ref: "peer:stdio",
          memory_mb: 512
        },
        authorize?: false
      )
      |> Ash.create!()

      assert :ok = SampleGateways.sample(gateway)
    end
  end

  describe "a start waits while the slice or the host stalls on memory" do
    # protects: the slice's some line and the host's full line hold a start
    setup %{dir: dir, host: host} do
      with_config(:lagrange_hosting, [
        {Placements, mechanisms: [PlacedMechanism], admission_wait_ms: 0, pressure_limit: 10.0}
      ])

      %{gateway: local_gateway(4096), slice: Path.join(dir, "memory.pressure"), host: host}
    end

    defp stall(path, some, full) do
      File.write!(
        path,
        "some avg10=#{some} avg60=0.00 avg300=0.00 total=0\n" <>
          "full avg10=#{full} avg60=0.00 avg300=0.00 total=0\n"
      )
    end

    defp scope(dir, name, current_mb, high_mb, some, full) do
      scope = Path.join(dir, "sandbox-#{name}.scope")
      File.mkdir_p!(scope)
      File.write!(Path.join(scope, "memory.current"), "#{current_mb * @mib}\n")
      File.write!(Path.join(scope, "memory.high"), "#{high_mb * @mib}\n")
      path = Path.join(scope, "memory.pressure")
      stall(path, some, full)
      path
    end

    defp admitted?(gateway) do
      capture_log(fn -> send(self(), Placements.admit(PlacedMechanism, browser(512))) end)

      receive do
        {:ok, holder} when is_pid(holder) ->
          assert reload(gateway).memory_reserved_mb == 512
          :ok = Placements.discharge(holder)
          true

        {:error, :no_capacity} ->
          assert reload(gateway).memory_reserved_mb == 0
          false
      end
    end

    test "a slice past the limit holds the start", ctx do
      stall(ctx.slice, "25.00", "0.00")
      refute admitted?(ctx.gateway)
    end

    test "a calm slice and host take the start", ctx do
      stall(ctx.slice, "2.00", "0.00")
      stall(ctx.host, "2.00", "0.00")
      assert admitted?(ctx.gateway)
    end

    test "no pressure file to read does not hold the start", ctx do
      assert admitted?(ctx.gateway)
    end

    test "a host whose every task stalls holds the start its calm slice would take", ctx do
      stall(ctx.slice, "2.00", "0.00")
      stall(ctx.host, "30.00", "30.00")
      refute admitted?(ctx.gateway)
    end

    test "a host where only some tasks wait keeps taking starts", ctx do
      stall(ctx.slice, "2.00", "0.00")
      stall(ctx.host, "40.00", "3.00")
      assert admitted?(ctx.gateway)
    end

    test "a sandbox stalling on its own memory.high holds no other start", ctx do
      throttled = scope(ctx.dir, "a", 435, 428, "46.00", "40.00")
      calm = scope(ctx.dir, "b", 100, 428, "1.00", "0.00")
      stall(ctx.slice, "46.00", "0.00")
      stall(ctx.host, "52.00", "42.00")
      assert admitted?(ctx.gateway)

      stall(calm, "25.00", "0.00")
      refute admitted?(ctx.gateway)

      stall(calm, "1.00", "0.00")
      stall(throttled, "46.00", "10.00")
      refute admitted?(ctx.gateway)
    end
  end
end
