defmodule Lagrange.Verification.RuntimeTest do
  @moduledoc """
  `verification/FR-004`, `verification/FR-005`: `Lagrange.Verification.Runtime.check/5`
  raises in `:assert` and, in `:record`, returns `:ok`, emits one event and
  hands the violation to the recorder, which may fail without failing the
  caller.
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Verification.{Runtime, Violated}

  defmodule Recorder do
    @behaviour Lagrange.Verification.Recorder
    def record(violation), do: send(self(), {:recorded, violation})
  end

  defmodule Failing do
    @behaviour Lagrange.Verification.Recorder
    def record(_violation), do: raise("recorder down")
  end

  defp with_config(config, fun) do
    old = Lagrange.Config.get_env(:lagrange_resource, Lagrange.Verification.Runtime, [])

    LagrangeTestKit.Config.with_config(:lagrange_resource, %{
      Lagrange.Verification.Runtime => Keyword.merge(old, config)
    })

    try do
      fun.()
    after
      LagrangeTestKit.Config.with_config(:lagrange_resource, %{
        Lagrange.Verification.Runtime => old
      })
    end
  end

  @tag subject: "Lagrange.Verification/check-holds-ok-either-mode"
  test "a check that holds is :ok in either mode" do
    for mode <- [:assert, :record] do
      assert :ok =
               with_config([mode: mode], fn ->
                 Runtime.check("S.a", :ensures, "M.f/2", true, %{})
               end)
    end
  end

  @tag subject: "Lagrange.Verification/assert-failed-check-raises-naming"
  test "in :assert a failed check raises, naming subject, check and function" do
    error =
      assert_raise Violated, fn ->
        with_config([mode: :assert], fn ->
          Runtime.check("Ledger.withdraw", :ensures, "Checks.dropped?/2", false, %{})
        end)
      end

    assert Exception.message(error) == "Ledger.withdraw: ensures Checks.dropped?/2 does not hold"
  end

  @tag subject: "Lagrange.Verification/record-failed-check-ok-emits"
  test "in :record a failed check is :ok, emits one event and is recorded" do
    handler = "runtime-test-#{System.unique_integer([:positive])}"
    parent = self()

    :telemetry.attach(
      handler,
      Runtime.event(),
      fn _, measurements, metadata, _ ->
        send(parent, {:event, measurements, metadata})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)
    tenant = Ecto.UUID.generate()

    assert :ok =
             with_config([mode: :record, recorder: Recorder], fn ->
               Runtime.check("S.a", :invariant, "M.f/2", false, %{
                 tenant_id: tenant,
                 detail: %{"k" => 1}
               })
             end)

    assert_receive {:event, %{count: 1}, metadata}

    assert metadata == %{
             subject: "S.a",
             check: :invariant,
             function: "M.f/2",
             tenant_id: tenant,
             run_id: nil
           }

    assert_receive {:recorded, %{subject: "S.a", detail: %{"k" => 1}, tenant_id: ^tenant}}
    refute_receive {:event, _, _}
  end

  @tag subject: "Lagrange.Verification/deferred-violation-goes-defer-function"
  test "a deferred violation goes to the defer function, not the recorder" do
    defer = &send(self(), {:deferred, &1})

    with_config([mode: :record, recorder: Recorder], fn ->
      Runtime.check("S.a", :ensures, "M.f/2", false, %{defer: defer})
    end)

    assert_receive {:deferred, %{subject: "S.a"}}
    refute_receive {:recorded, _}
  end

  @tag subject: "Lagrange.Verification/failing-recorder-logged-check-still"
  test "a failing recorder is logged and the check is still :ok" do
    log =
      capture_log(fn ->
        assert :ok =
                 with_config([mode: :record, recorder: Failing], fn ->
                   Runtime.check("S.a", :ensures, "M.f/2", false, %{})
                 end)
      end)

    assert log =~ "recorder down"
  end

  @tag subject: "Lagrange.Verification/check-raises-fails-while-recording"
  test "a check that raises fails while recording and raises while asserting" do
    boom = fn -> raise ArgumentError, "boom" end

    capture_log(fn ->
      refute with_config([mode: :record], fn -> Runtime.holds?(fn _ -> boom.() end, [1]) end)
    end)

    assert_raise ArgumentError, fn ->
      with_config([mode: :assert], fn -> Runtime.holds?(fn _ -> boom.() end, [1]) end)
    end
  end

  @tag subject: "Lagrange.Verification/true-holds"
  test "only true holds" do
    refute Runtime.holds?(fn _ -> :ok end, [1])
    assert Runtime.holds?({Kernel, :is_integer}, [1])
    assert Runtime.name({Kernel, :is_integer}, 1) == "Kernel.is_integer/1"
    assert Runtime.name(&Enum.empty?/1, 1) == "Enum.empty?/1"
  end
end
