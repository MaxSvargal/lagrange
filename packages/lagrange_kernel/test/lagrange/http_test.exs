defmodule Lagrange.HttpTest do
  @moduledoc "`agents/FR-318`: the cap, the error kinds and the defaults of `Lagrange.Http`."
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Http

  @stub [plug: {Req.Test, __MODULE__}]

  describe "agents/FR-318" do
    @tag subject: "Lagrange.Http/body-over-cap-refused-too"
    test "a body over the cap is refused as too large, and the cap hit names the port" do
      Req.Test.stub(__MODULE__, &Plug.Conn.send_resp(&1, 200, :binary.copy("x", 3_000)))

      log =
        capture_log(fn ->
          assert {:error, %{kind: :too_large, status: 200}} =
                   Http.request(:big_port, [url: "http://svc.test/a"] ++ @stub, cap: 1_000)
        end)

      assert log =~ ":big_port answered more than 1000 bytes"
    end

    @tag subject: "Lagrange.Http/body-within-cap-read-whole"
    test "a body within the cap is read whole and JSON is decoded" do
      Req.Test.stub(__MODULE__, &Req.Test.json(&1, %{"ok" => :binary.copy("y", 500)}))

      assert {:ok, %{status: 200, body: %{"ok" => ok}}} =
               Http.request(:port, [url: "http://svc.test/a"] ++ @stub, cap: 1_000)

      assert byte_size(ok) == 500
    end

    @tag subject: "Lagrange.Http/each-failure-names-kind"
    test "each failure names its kind" do
      for {status, kind} <- [
            {401, :unauthorized},
            {403, :unauthorized},
            {404, :refused},
            {422, :refused},
            {500, :unreachable},
            {503, :unreachable}
          ] do
        Req.Test.stub(__MODULE__, fn conn ->
          conn |> Plug.Conn.put_status(status) |> Req.Test.json(%{"error" => "no"})
        end)

        assert {:error, %{kind: ^kind, status: ^status, reason: %{"error" => "no"}}} =
                 Http.request(:port, [url: "http://svc.test/a"] ++ @stub)
      end

      Req.Test.stub(__MODULE__, &Req.Test.transport_error(&1, :econnrefused))

      assert {:error, %{kind: :unreachable, status: nil} = error} =
               Http.request(:port, [url: "http://svc.test/a"] ++ @stub)

      assert Http.describe(error) =~ "unreachable"
    end

    @tag subject: "Lagrange.Http/nothing-retried-default"
    test "nothing is retried by default" do
      test = self()

      Req.Test.stub(__MODULE__, fn conn ->
        send(test, :asked)
        Plug.Conn.send_resp(conn, 503, "busy")
      end)

      assert {:error, %{kind: :unreachable}} =
               Http.request(:port, [url: "http://svc.test/a", method: :get] ++ @stub)

      assert_received :asked
      refute_received :asked

      Req.Test.stub(__MODULE__, fn conn ->
        send(test, :asked)
        Req.Test.transport_error(conn, :timeout)
      end)

      assert {:error, %{kind: :unreachable}} =
               Http.request(:port, [url: "http://svc.test/a", method: :get] ++ @stub)

      assert_received :asked
      refute_received :asked
    end

    # The test accepts nothing while the request runs: the kernel queues each
    # connection for `accept/2` either way, so counting them after the request
    # returned is exact. An accepting process raced the request under load.
    @tag subject: "Lagrange.Http/service-never-answers-one-wait"
    test "a service that never answers is one wait of the receive timeout" do
      {listen, port} = never_answering()

      assert {:error, %{kind: :unreachable, status: nil}} =
               Http.request(:port, url: "http://127.0.0.1:#{port}/", receive_timeout: 200)

      assert {:ok, _} = :gen_tcp.accept(listen, 0)
      assert {:error, :timeout} = :gen_tcp.accept(listen, 0)
    end

    # The timing half of the claim above: on a loaded machine the wall clock
    # measures the machine. `mix test.live` runs it.
    @tag :benchmark
    @tag subject: "Lagrange.Http/service-never-answers-within-the-timeout"
    test "a service that never answers costs about the receive timeout" do
      {_listen, port} = never_answering()
      started = System.monotonic_time(:millisecond)

      assert {:error, %{kind: :unreachable}} =
               Http.request(:port, url: "http://127.0.0.1:#{port}/", receive_timeout: 200)

      assert System.monotonic_time(:millisecond) - started < 5_000
    end
  end

  defp never_answering do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}])
    {:ok, port} = :inet.port(listen)
    {listen, port}
  end
end
