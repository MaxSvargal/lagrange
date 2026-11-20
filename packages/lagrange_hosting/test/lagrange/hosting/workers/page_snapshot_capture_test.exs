defmodule Lagrange.Hosting.Workers.PageSnapshotCaptureTest do
  @moduledoc """
  The idle sweep captures what an anonymous visitor gets before it stops a
  sandbox, and a deployment going live discards it (`sandbox/FR-330`).
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Artifact
  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.Routing
  alias Lagrange.Hosting.Routing.PageSnapshot
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.IdleSandboxSweepWorker
  alias Lagrange.Hosting.Workers.RequestActivityScrapeWorker
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @home """
  <html><head><link rel="stylesheet" href="/assets/app.css?vsn=d">
  <script src="/assets/app.js"></script></head>
  <body><a href="/about">About</a> <a href="/private">Account</a> <a href="/mine">Mine</a>
  <a href="https://elsewhere.example.com/x">Away</a></body></html>
  """

  @pages %{
    "/" => {[{"content-type", "text/html; charset=utf-8"}], @home},
    "/about" => {[{"content-type", "text/html; charset=utf-8"}], "<p>About us</p>"},
    "/assets/app.css" => {[{"content-type", "text/css"}], "body{color:red}"},
    "/assets/app.js" => {[{"content-type", "text/javascript"}], "alert(1)"},
    "/private" =>
      {[{"content-type", "text/html"}, {"set-cookie", "_session=abc"}], "<p>Your account</p>"},
    "/mine" => {[{"content-type", "text/html"}, {"cache-control", "private"}], "<p>Mine</p>"}
  }

  setup do
    stack = Mechanism.install(:healthy, stack: :recording)
    with_config(:lagrange_hosting, [{IdleSandboxSweepWorker, enabled?: true}])
    scraped()
    %{stack: stack, tenant: Tenancy.active_tenant()}
  end

  @tag scenario: "sandbox/FR-330/S1"
  test "the sweep captures the home page and what it links before it stops", ctx do
    %{environment: environment, record: record} = idle(ctx, serve(@pages))

    assert :ok = perform_job(IdleSandboxSweepWorker, %{})

    assert state(record) == :stopped
    snapshot = paths(environment)
    assert snapshot["/"].body == @home
    assert snapshot["/"].content_type == "text/html; charset=utf-8"
    assert snapshot["/about"].body == "<p>About us</p>"
    assert snapshot["/assets/app.css"].body == "body{color:red}"
    refute Map.has_key?(snapshot, "/assets/app.js")
  end

  @tag scenario: "sandbox/FR-330/S2"
  test "a page that sets a cookie or is private is left out", ctx do
    %{environment: environment} = idle(ctx, serve(@pages))

    assert :ok = perform_job(IdleSandboxSweepWorker, %{})

    snapshot = paths(environment)
    assert Map.has_key?(snapshot, "/")
    refute Map.has_key?(snapshot, "/private")
    refute Map.has_key?(snapshot, "/mine")
  end

  @tag scenario: "sandbox/FR-330/S3"
  test "an application that does not answer is stopped all the same, with no snapshot", ctx do
    %{environment: environment, record: record} = idle(ctx, "127.0.0.1:1")

    assert :ok = perform_job(IdleSandboxSweepWorker, %{})

    assert state(record) == :stopped
    assert paths(environment) == %{}
  end

  @tag scenario: "sandbox/FR-330/S4"
  test "a deployment going live discards the snapshot", ctx do
    %{environment: environment} = idle(ctx, serve(@pages))
    assert :ok = perform_job(IdleSandboxSweepWorker, %{})
    assert paths(environment) != %{}

    deploy(ctx.tenant, environment)

    assert paths(environment) == %{}
  end

  defp serve(pages) do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}, backlog: 64])
    {:ok, port} = :inet.port(listen)
    server = spawn(fn -> accept(listen, pages) end)
    :ok = :gen_tcp.controlling_process(listen, server)
    on_exit(fn -> Process.exit(server, :kill) end)
    "127.0.0.1:#{port}"
  end

  defp accept(listen, pages) do
    case :gen_tcp.accept(listen) do
      {:ok, client} ->
        pid = spawn(fn -> receive(do: (:owned -> respond(client, pages))) end)
        :ok = :gen_tcp.controlling_process(client, pid)
        send(pid, :owned)
        accept(listen, pages)

      {:error, _closed} ->
        :ok
    end
  end

  defp respond(client, pages) do
    :ok = :inet.setopts(client, packet: :http_bin)

    with {:ok, {:http_request, _method, {:abs_path, target}, _version}} <-
           :gen_tcp.recv(client, 0, 5_000),
         {:ok, cookie?} <- drain(client, false) do
      path = target |> URI.parse() |> Map.fetch!(:path)

      {status, headers, body} =
        case Map.fetch(pages, path) do
          {:ok, _page} when cookie? -> {400, [], "a capture sent a cookie"}
          {:ok, {headers, body}} -> {200, headers, body}
          :error -> {404, [], "not found"}
        end

      head = Enum.map_join(headers, fn {name, value} -> "#{name}: #{value}\r\n" end)

      :gen_tcp.send(
        client,
        "HTTP/1.1 #{status} X\r\n#{head}content-length: #{byte_size(body)}\r\n" <>
          "connection: close\r\n\r\n" <> body
      )
    end

    :gen_tcp.close(client)
  end

  defp drain(client, cookie?) do
    case :gen_tcp.recv(client, 0, 5_000) do
      {:ok, {:http_header, _, :Cookie, _, _}} -> drain(client, true)
      {:ok, {:http_header, _, _, _, _}} -> drain(client, cookie?)
      {:ok, :http_eoh} -> {:ok, cookie?}
      other -> other
    end
  end

  defp idle(%{stack: stack, tenant: tenant}, address) do
    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "sleepy"},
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

    record =
      SandboxRecord
      |> Ash.Changeset.for_create(
        :provision,
        %{
          id: Ash.UUID.generate(),
          owner_ref: tenant.id,
          template_ref: environment.template_name,
          environment_ref: to_string(environment.id),
          mechanism: stack
        },
        authorize?: false
      )
      |> Ash.create!()
      |> Ash.update!(%{}, action: :mark_starting, authorize?: false)
      |> Ash.update!(%{address: address}, action: :mark_running, authorize?: false)

    Mechanism.set_status(record, :running)
    long_ago = DateTime.add(DateTime.utc_now(), -1, :day)

    TestRepo.query!(
      "UPDATE hosting_records SET last_request_at = $1, state_changed_at = $1 WHERE id = $2",
      [long_ago, record.id]
    )

    %{environment: environment, record: record}
  end

  defp state(record), do: Ash.get!(SandboxRecord, record.id, authorize?: false).state

  defp paths(environment) do
    environment.id
    |> Routing.page_snapshots!(authorize?: false)
    |> Map.new(fn %PageSnapshot{} = page -> {page.path, page} end)
  end

  defp scraped do
    now = DateTime.utc_now()

    TestRepo.insert!(%Oban.Job{
      worker: inspect(RequestActivityScrapeWorker),
      queue: "hosting_idle",
      args: %{},
      state: "completed",
      attempt: 1,
      attempted_at: now,
      completed_at: now,
      meta: %{"authoritative" => true}
    })
  end

  defp deploy(tenant, environment) do
    commit = 20 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)

    artifact =
      Ash.create!(
        Artifact,
        %{
          owner_ref: tenant.id,
          project_ref: environment.project_id,
          source_environment_ref: environment.id,
          commit_sha: commit,
          tree_sha: "t" <> commit,
          migration_versions: []
        },
        action: :build,
        authorize?: false
      )

    deployment =
      Ash.create!(
        Deployment,
        %{
          owner_ref: tenant.id,
          environment_ref: environment.id,
          artifact_ref: artifact.id,
          tier: :restart,
          tier_reason: "a test deployment"
        },
        action: :admit,
        authorize?: false
      )

    Enum.reduce([:proving, :building, :migrating, :applying, :smoking, :live], deployment, fn
      state, acc -> Ash.update!(acc, %{to: state}, action: :advance, authorize?: false)
    end)
  end
end
