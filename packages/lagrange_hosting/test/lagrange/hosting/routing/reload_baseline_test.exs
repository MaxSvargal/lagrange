defmodule Lagrange.Hosting.Routing.ReloadBaselineTest do
  @moduledoc """
  `routing/FR-060/S1` -- a host served after a route change is recorded.
  `routing/FR-060/S2` -- a host not served since the route change is not recorded.
  `routing/FR-060/S3` -- a reset the platform did not cause still holds the sweep.
  `routing/FR-060/S4` -- an unchanged route set is not written.
  `routing/FR-051/S3` -- a quiet pass after the platform's own route change is authoritative.

  The admin socket is a stub that resets its counters on a configuration
  write, as the proxy does on a reload.
  """
  # Sync: app_env -- the reconciler's switch and the admin socket are node-wide.
  use Lagrange.Platform.DataCase,
    async: false,
    reason: "the reconciler's switch and the admin socket are node-wide"

  @moduletag :capture_log

  import Ecto.Query, only: [from: 2]
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.Routing.CaddyClient
  alias Lagrange.Hosting.Routing.CaddyReconciler
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Workers.RequestActivityScrapeWorker, as: Worker
  alias Lagrange.Platform.TestRepo

  @quiet_body """
  # TYPE go_goroutines gauge
  go_goroutines 24
  """

  defmodule Source do
    @moduledoc false
    def routes, do: :persistent_term.get({__MODULE__, :routes}, [])
  end

  setup do
    :persistent_term.put({Source, :routes}, [])
    on_exit(fn -> :persistent_term.erase({Source, :routes}) end)

    {:ok, proxy} =
      Agent.start_link(fn -> %{body: "", after_write: nil, writes: 0, refuse_writes: false} end)

    socket = start_admin_stub(proxy)

    with_config(:lagrange_hosting, [
      {CaddyReconciler, enabled: true},
      {CaddyClient, admin_socket: socket}
    ])

    reconciler =
      start_supervised!(
        {CaddyReconciler,
         name: :"reload_baseline_#{System.unique_integer([:positive])}",
         source: Source,
         interval: :timer.hours(1),
         client_opts: [admin_socket: socket]}
      )

    assert {:ok, 0} = CaddyReconciler.reconcile(reconciler)

    Map.merge(served(), %{proxy: proxy, reconciler: reconciler})
  end

  describe "a reload the platform caused" do
    @tag scenario: "routing/FR-060/S1"
    test "a host served after a route change is recorded", ctx do
      baseline(ctx, %{ctx.hostname => 5})

      reload(ctx, exposition(%{ctx.hostname => 2}))
      assert :ok = run_pass()

      assert %{authoritative?: true} = Worker.last_pass()
      assert last_request_at(ctx.sandbox) != nil
    end

    @tag scenario: "routing/FR-060/S2"
    test "a host not served since the route change is not recorded", ctx do
      other = unique_hostname("other")
      baseline(ctx, %{ctx.hostname => 5, other => 3})

      reload(ctx, exposition(%{other => 1}))
      assert :ok = run_pass()

      assert %{authoritative?: true} = Worker.last_pass()
      assert last_request_at(ctx.sandbox) == nil
    end

    @tag scenario: "routing/FR-051/S3"
    test "a quiet pass after the platform's own route change is authoritative", ctx do
      baseline(ctx, %{ctx.hostname => 5})

      reload(ctx, @quiet_body)
      assert :ok = run_pass()

      assert %{authoritative?: true, counts: counts} = Worker.last_pass()
      assert counts == %{}
      assert last_request_at(ctx.sandbox) == nil
    end
  end

  describe "a quiet proxy" do
    @tag scenario: "routing/FR-051/S1"
    test "a quiet proxy completes the pass rather than failing it", ctx do
      serve(ctx.proxy, @quiet_body)
      assert :ok = run_pass()
    end

    @tag scenario: "routing/FR-051/S2"
    test "the quiet pass writes no activity and does not license the idle sweep", ctx do
      serve(ctx.proxy, @quiet_body)
      assert :ok = run_pass()

      assert %{authoritative?: false, counts: counts} = Worker.last_pass()
      assert counts == %{}
    end
  end

  describe "anything else" do
    @tag scenario: "routing/FR-060/S3"
    test "a reset the platform did not cause still holds the sweep", ctx do
      baseline(ctx, %{ctx.hostname => 5})

      serve(ctx.proxy, exposition(%{ctx.hostname => 2}))
      assert :ok = run_pass()

      assert %{authoritative?: false} = Worker.last_pass()
      assert last_request_at(ctx.sandbox) == nil
    end

    @tag scenario: "routing/FR-060/S4/reload-baseline"
    test "an unchanged route set is not written", ctx do
      assert {:ok, 0} = CaddyReconciler.reconcile(ctx.reconciler)

      assert Agent.get(ctx.proxy, & &1.writes) == 0
    end
  end

  describe "an open connection" do
    @tag subject:
           "Lagrange.Hosting.Workers.RequestActivityScrapeWorker/an-open-request-is-activity"
    test "a host with a request open and no new one is recorded", ctx do
      baseline(ctx, %{ctx.hostname => 5})

      serve(ctx.proxy, exposition(%{ctx.hostname => 5}) <> in_flight(ctx.hostname, 3))
      assert :ok = run_pass()

      assert last_request_at(ctx.sandbox) != nil
    end

    @tag subject:
           "Lagrange.Hosting.Workers.RequestActivityScrapeWorker/an-open-request-is-activity"
    test "a quiet pass still records a host with a request open", ctx do
      serve(ctx.proxy, @quiet_body <> in_flight(ctx.hostname, 1))
      assert :ok = run_pass()

      assert %{authoritative?: false} = Worker.last_pass()
      assert last_request_at(ctx.sandbox) != nil
    end

    @tag subject:
           "Lagrange.Hosting.Workers.RequestActivityScrapeWorker/an-open-request-is-activity"
    test "a closed connection is not activity", ctx do
      baseline(ctx, %{ctx.hostname => 5})

      serve(ctx.proxy, exposition(%{ctx.hostname => 5}) <> in_flight(ctx.hostname, 0))
      assert :ok = run_pass()

      assert last_request_at(ctx.sandbox) == nil
    end
  end

  describe "the write and the pass around it" do
    @tag subject:
           "Lagrange.Hosting.Routing.CaddyClient/before-write-runs-for-a-changed-configuration"
    test "before_write runs for a changed configuration, its completer after the post", ctx do
      test = self()
      routes = [%{hostname: ctx.hostname, upstream: "127.0.0.1:4111"}]

      opts = [
        before_write: fn ->
          send(test, {:writes_before, Agent.get(ctx.proxy, & &1.writes)})
          fn -> send(test, {:writes_after, Agent.get(ctx.proxy, & &1.writes)}) end
        end
      ]

      assert {:ok, 1} = CaddyClient.replace_routes(routes, opts)
      assert_received {:writes_before, 0}
      assert_received {:writes_after, 1}
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyClient/a-refused-write-never-runs-the-completer"
    test "a refused write never runs the completer", ctx do
      test = self()
      Agent.update(ctx.proxy, &%{&1 | refuse_writes: true})
      routes = [%{hostname: ctx.hostname, upstream: "127.0.0.1:4111"}]

      assert {:error, {:write_failed, 500, _}} =
               CaddyClient.replace_routes(routes,
                 before_write: fn ->
                   send(test, :before)
                   fn -> send(test, :after) end
                 end
               )

      assert_received :before
      refute_received :after
    end

    @tag subject:
           "Lagrange.Hosting.Workers.RequestActivityScrapeWorker/pass-before-reload-is-unmarked-until-completed"
    test "the pass before a reload completes with its counts, unmarked until told", ctx do
      serve(ctx.proxy, exposition(%{ctx.hostname => 5}))

      mark = Worker.pass_before_reload()

      assert %{counts: %{} = counts, reload_follows?: false} = Worker.last_pass()
      assert counts == %{ctx.hostname => 5}

      assert :ok = mark.()
      assert %{counts: ^counts, reload_follows?: true} = Worker.last_pass()
    end

    @tag scenario: "routing/FR-060/S3"
    test "a refused write leaves the next pass comparing as before", ctx do
      baseline(ctx, %{ctx.hostname => 5})
      Agent.update(ctx.proxy, &%{&1 | refuse_writes: true})

      :persistent_term.put({Source, :routes}, [
        %{hostname: ctx.hostname, upstream: "127.0.0.1:4111"}
      ])

      assert {:error, _} = CaddyReconciler.reconcile(ctx.reconciler)

      serve(ctx.proxy, exposition(%{ctx.hostname => 2}))
      assert :ok = run_pass()
      assert %{authoritative?: false} = Worker.last_pass()
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyReconciler/a-failed-pass-does-not-stop-the-write"
    test "a pass that fails does not stop the write", ctx do
      serve(ctx.proxy, "not an exposition {")

      :persistent_term.put({Source, :routes}, [
        %{hostname: ctx.hostname, upstream: "127.0.0.1:4111"}
      ])

      assert {:ok, 1} = CaddyReconciler.reconcile(ctx.reconciler)
      assert Agent.get(ctx.proxy, & &1.writes) == 1
    end

    @tag subject: "Lagrange.Hosting.Routing.CaddyReconciler/a-disabled-reconciler-runs-no-pass"
    test "a disabled reconciler runs no pass before its write", ctx do
      with_config(:lagrange_hosting, [{CaddyReconciler, enabled: false}])
      serve(ctx.proxy, exposition(%{ctx.hostname => 5}))

      :persistent_term.put({Source, :routes}, [
        %{hostname: ctx.hostname, upstream: "127.0.0.1:4111"}
      ])

      assert {:ok, 1} = CaddyReconciler.reconcile(ctx.reconciler)
      assert Worker.last_pass() == nil
    end
  end

  defp baseline(ctx, counts) do
    serve(ctx.proxy, exposition(counts))
    assert :ok = run_pass()
    serve(ctx.proxy, exposition(counts))
    assert :ok = run_pass()
    assert %{authoritative?: true} = Worker.last_pass()
    clear_last_request(ctx.sandbox)
  end

  defp reload(ctx, body_after_write) do
    Agent.update(ctx.proxy, &%{&1 | after_write: body_after_write})

    :persistent_term.put({Source, :routes}, [
      %{hostname: ctx.hostname, upstream: "127.0.0.1:4111"}
    ])

    assert {:ok, 1} = CaddyReconciler.reconcile(ctx.reconciler)
    assert Agent.get(ctx.proxy, & &1.writes) == 1
  end

  defp serve(proxy, body), do: Agent.update(proxy, &%{&1 | body: body})

  defp unique_hostname(prefix), do: "#{prefix}-#{System.unique_integer([:positive])}.example.test"

  defp served do
    tenant_id = Ash.UUID.generate()

    project =
      Ash.create!(Project, %{owner_ref: tenant_id, name: "reload"},
        action: :create,
        authorize?: false
      )

    environment =
      Ash.create!(
        Environment,
        %{
          project_id: project.id,
          name: "env-#{System.unique_integer([:positive])}",
          target_stack: :elixir,
          template_name: "elixir",
          idle_timeout_seconds: 300,
          network_allowlist: nil
        },
        action: :create,
        authorize?: false
      )

    hostname = unique_hostname("reload")

    Ash.create!(
      DomainRegistration,
      %{hostname: hostname, kind: :derived, environment_id: environment.id, tenant_id: tenant_id},
      action: :attach,
      authorize?: false
    )

    sandbox =
      Ash.create!(
        SandboxRecord,
        %{
          id: Ash.UUID.generate(),
          owner_ref: tenant_id,
          template_ref: environment.template_name,
          environment_ref: to_string(environment.id),
          mechanism: :elixir
        },
        action: :provision,
        authorize?: false
      )
      |> Ash.update!(%{}, action: :mark_starting, authorize?: false)
      |> Ash.update!(
        %{address: "127.0.0.1:4111", mechanism_ref: "ref-#{System.unique_integer([:positive])}"},
        action: :mark_running,
        authorize?: false
      )

    %{hostname: hostname, sandbox: sandbox}
  end

  defp last_request_at(sandbox) do
    SandboxRecord |> Ash.get!(sandbox.id, authorize?: false) |> Map.fetch!(:last_request_at)
  end

  defp clear_last_request(sandbox) do
    TestRepo.update_all(
      from(s in SandboxRecord, where: s.id == ^sandbox.id),
      set: [last_request_at: nil]
    )
  end

  defp exposition(counts) do
    Enum.reduce(counts, "# TYPE caddy_http_requests_total counter\n", fn {host, value}, text ->
      text <> ~s|caddy_http_requests_total{code="200",host="#{host}",server="srv0"} #{value}\n|
    end)
  end

  defp in_flight(host, open) do
    ~s|caddy_http_requests_in_flight{handler="reverse_proxy",host="#{host}",server="srv0"} #{open}\n|
  end

  defp run_pass do
    job =
      %{}
      |> Oban.Job.new(worker: inspect(Worker), queue: "hosting_idle")
      |> TestRepo.insert!()

    with :ok <- Worker.perform(%Oban.Job{id: job.id}) do
      TestRepo.update_all(from(j in Oban.Job, where: j.id == ^job.id),
        set: [state: "completed", completed_at: NaiveDateTime.utc_now()]
      )

      :ok
    end
  end

  defp start_admin_stub(proxy) do
    path = Path.join("/tmp", "axr-#{System.unique_integer([:positive])}.sock")
    File.rm(path)

    {:ok, listen} =
      :gen_tcp.listen(0, [
        {:ifaddr, {:local, path}},
        :binary,
        packet: :http_bin,
        active: false,
        reuseaddr: true
      ])

    server = spawn(fn -> accept_loop(listen, proxy) end)

    on_exit(fn ->
      Process.exit(server, :kill)
      :gen_tcp.close(listen)
      File.rm(path)
    end)

    path
  end

  defp accept_loop(listen, proxy) do
    case :gen_tcp.accept(listen) do
      {:ok, socket} ->
        answer(socket, proxy)
        accept_loop(listen, proxy)

      {:error, _closed} ->
        :ok
    end
  end

  defp answer(socket, proxy) do
    {method, request_path, length} = request(socket, nil, nil, 0)
    :inet.setopts(socket, packet: :raw)
    if length > 0, do: :gen_tcp.recv(socket, length, 5_000)

    {status, body} = respond(proxy, method, request_path)

    :gen_tcp.send(socket, [
      "HTTP/1.1 #{status}\r\ncontent-type: application/json\r\ncontent-length: ",
      Integer.to_string(byte_size(body)),
      "\r\nconnection: close\r\n\r\n",
      body
    ])

    :gen_tcp.close(socket)
  end

  defp respond(proxy, :GET, "/metrics" <> _), do: {"200 OK", Agent.get(proxy, & &1.body)}
  defp respond(_proxy, :GET, _config), do: {"200 OK", ~s|{"routes":[]}|}

  defp respond(proxy, _write, _path) do
    if Agent.get(proxy, & &1.refuse_writes) do
      {"500 Internal Server Error", "refused"}
    else
      Agent.update(proxy, fn state ->
        %{state | writes: state.writes + 1, body: state.after_write || state.body}
      end)

      {"200 OK", ""}
    end
  end

  defp request(socket, method, path, length) do
    case :gen_tcp.recv(socket, 0, 5_000) do
      {:ok, {:http_request, verb, {:abs_path, abs}, _version}} ->
        request(socket, verb, abs, length)

      {:ok, {:http_header, _, :"Content-Length", _, value}} ->
        request(socket, method, path, String.to_integer(value))

      {:ok, :http_eoh} ->
        {method, path, length}

      {:ok, _other} ->
        request(socket, method, path, length)

      {:error, _reason} ->
        {method, path, length}
    end
  end
end
