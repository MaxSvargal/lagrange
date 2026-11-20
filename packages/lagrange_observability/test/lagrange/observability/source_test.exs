defmodule Lagrange.Observability.SourceTest do
  @moduledoc "Every machine the platform knows is a source with its own write-only token (`observability/FR-024`)."
  use Lagrange.Observability.DataCase, async: true

  alias Lagrange.Observability
  alias Lagrange.Observability.Batch
  alias Lagrange.Observability.Source
  alias Lagrange.Observability.Test.Otlp

  defp enroll(name) do
    source = Observability.enroll_source!(name, :server, "ops", authorize?: false)
    {source, source.__metadata__.token}
  end

  defp batches, do: Ash.read!(Batch, authorize?: false)

  @tag scenario: "observability/FR-024/S1"
  test "a token writes only its own source" do
    {a, a_token} = enroll("source-a")
    {b, _b_token} = enroll("source-b")

    body =
      Otlp.metrics([{"system.cpu.utilization", "1", 0.5, %{}}], %{
        "host.name" => "source-b",
        "service.instance.id" => b.id
      })

    assert Otlp.post("/metrics", a_token, body, 1).status == 200
    assert [batch] = batches()
    assert batch.source_id == a.id
    assert [%{"source" => source, "attributes" => attrs}] = batch.payload["records"]
    assert source == a.id
    assert attrs["host.name"] == "source-b"

    for {method, path} <- [{:get, "/metrics"}, {:get, "/sources"}, {:post, "/sources"}] do
      assert Otlp.post(path, a_token, %{}, nil, method).status == 403
    end

    assert length(batches()) == 1
  end

  test "enrolling an active name again keeps its token" do
    {source, token} = enroll("source-again")
    again = Observability.enroll_source!("source-again", :server, "ops", authorize?: false)

    assert again.id == source.id
    assert again.__metadata__.token == nil
    assert Otlp.post("/metrics", token, Otlp.metrics([]), 1).status == 200
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "observability/FR-024/S2"
  test "converge enrolls a host once and a removed host is refused", %{tmp_dir: dir} do
    hosts = "dev1:server:ops"

    assert {:ok, first} = Observability.Commands.converge(dir, hosts)
    token = File.read!(Path.join(dir, "dev1.token"))
    refute first =~ token
    assert File.stat!(Path.join(dir, "dev1.token")).mode |> Bitwise.band(0o777) == 0o600

    assert {:ok, second} = Observability.Commands.converge(dir, hosts)
    assert second =~ "kept dev1"
    assert File.read!(Path.join(dir, "dev1.token")) == token
    assert [%Source{name: "dev1"}] = Ash.read!(Source, authorize?: false)

    assert {:ok, third} = Observability.Commands.converge(dir, "")
    assert third =~ "revoked dev1"

    body = Otlp.metrics([{"system.cpu.utilization", "1", 0.5, %{}}])
    assert Otlp.post("/metrics", token, body, 1).status == 401
    assert batches() == []
  end

  @tag scenario: "observability/FR-024/S3"
  test "silence turns a source offline" do
    {source, _token} = enroll("quiet")

    source =
      source
      |> Ash.Changeset.for_update(:received, %{last_received_at: ~U[2026-11-19 12:00:00.000000Z]},
        authorize?: false
      )
      |> Ash.update!()

    assert Observability.source_status(source, ~U[2026-11-19 12:00:25Z]) == :online
    assert Observability.source_status(source, ~U[2026-11-19 12:00:31Z]) == :offline
  end

  test "an unknown or missing token is refused" do
    body = Otlp.metrics([{"system.cpu.utilization", "1", 0.5, %{}}])
    assert Otlp.post("/metrics", "nope", body, 1).status == 401
    assert Otlp.post("/metrics", nil, body, 1).status == 401
  end
end
