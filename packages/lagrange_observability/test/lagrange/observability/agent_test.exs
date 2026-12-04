defmodule Lagrange.Observability.AgentTest do
  @moduledoc "One agent per machine samples the host and forwards the gate events (`observability/FR-016`, `FR-023/S3`)."
  use Lagrange.Observability.DataCase, async: true

  @compile {:no_warn_undefined, [:memsup]}

  alias Lagrange.Observability
  alias Lagrange.Observability.Agent
  alias Lagrange.Observability.Batch
  alias Lagrange.Observability.Test.Otlp

  defmodule GzipRefused do
    @moduledoc "An ingest adapter that refuses a gzip body with 415 and serves a plain one."

    def run(request) do
      encoding = Req.Request.get_header(request, "content-encoding")
      send(self(), {:encoding, encoding})

      if encoding == ["gzip"],
        do: {request, Req.Response.new(status: 415, body: "{}")},
        else: Req.Plug.run(Req.Request.put_option(request, :plug, Lagrange.Observability.Ingest))
    end
  end

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @compile {:no_warn_undefined, [:cpu_sup, :memsup]}

  setup_all do
    Mix.ensure_application!(:os_mon)
    Agent.Sampler.start()
  end

  setup %{tmp_dir: dir} do
    source =
      Observability.enroll_source!("agent-#{System.unique_integer([:positive])}", :server, "ops",
        authorize?: false
      )

    token = source.__metadata__.token
    test = self()

    local = fn kind, body, seq ->
      send(test, {:sent, kind, body, seq})
      %{status: status} = Otlp.post("/" <> kind, token, body, seq)
      if status == 200, do: :ok, else: {:error, {:status, status}}
    end

    events = Path.join(dir, "events.jsonl")
    File.write!(events, "")
    %{source: source, local: local, events: events, dir: Path.join(dir, "state")}
  end

  defp records(source, kind) do
    Batch
    |> Ash.read!(authorize?: false)
    |> Enum.filter(&(&1.source_id == source.id))
    |> Enum.sort_by(& &1.seq)
    |> Enum.flat_map(& &1.payload["records"])
    |> Enum.filter(&(&1["kind"] == kind))
  end

  defp row(id, extra \\ %{}) do
    Map.merge(
      %{
        "v" => 1,
        "id" => id,
        "at" => "2026-11-19T10:52:03Z",
        "repo" => "lagrange",
        "lane" => "loop/x/lane-1",
        "change" => "report-every-machine-in-one-shape",
        "task" => "3.1",
        "actor" => "agent",
        "model" => nil,
        "effort" => nil,
        "sha" => "016a3c9a76c2d203f80991b89e4097f8807db99a",
        "kind" => "gate_step",
        "source" => "precommit",
        "ctx" => "inferred",
        "data" => %{"seconds" => 1.5, "status" => "failed", "steps" => [1, 2]}
      },
      extra
    )
  end

  defp append(events, rows),
    do: File.write!(events, Enum.map_join(rows, &(JSON.encode!(&1) <> "\n")), [:append])

  @tag scenario: "observability/FR-016/S1"
  test "the agent reports the host", %{source: source, local: local, dir: dir} do
    config = Agent.config(dir: dir, send: local, filesystems: ["/"])

    assert :ok = Agent.tick(config, DateTime.utc_now())

    metrics = records(source, "metric")
    names = MapSet.new(metrics, & &1["name"])

    for name <-
          ~w(system.cpu.utilization system.cpu.load_average.1m system.memory.usage system.filesystem.usage) do
      assert name in names
    end

    assert [%{"attributes" => %{"system.filesystem.mountpoint" => "/"}}] =
             Enum.filter(metrics, &(&1["name"] == "system.filesystem.usage"))

    assert [%{"attributes" => %{"system.filesystem.mountpoint" => "/"}, "value" => size}] =
             Enum.filter(metrics, &(&1["name"] == "system.filesystem.limit"))

    assert size > 0

    cores = :erlang.system_info(:logical_processors_available)
    [load] = Enum.filter(metrics, &(&1["name"] == "system.cpu.load_average.1m"))
    assert_in_delta load["value"], :cpu_sup.avg1() / 256 / cores, 1.0
    assert Agent.buffered(config) == []
  end

  test "the host name is sent whole, dots included" do
    {:ok, full} = :net.gethostname()

    %{"resourceMetrics" => [%{"resource" => %{"attributes" => attributes}}]} =
      Agent.Sampler.sample(DateTime.utc_now())

    assert %{"key" => "host.name", "value" => %{"stringValue" => to_string(full)}} in attributes
  end

  @net_dev """
  Inter-|   Receive                                                |  Transmit
   face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed
      lo: 9999999     100    0    0    0     0          0         0  9999999     100    0    0    0     0       0          0
    eth0: 1000       10    0    0    0     0          0         0     2000      20    0    0    0     0       0          0
    wlan0:  500        5    0    0    0     0          0         0      700       7    0    0    0     0       0          0
  """

  defp points(body) do
    %{"resourceMetrics" => [%{"scopeMetrics" => [%{"metrics" => metrics}]}]} = body

    for %{"name" => name, "unit" => unit, "gauge" => %{"dataPoints" => [point]}} <- metrics do
      attrs = Map.new(point["attributes"], &{&1["key"], &1["value"]["stringValue"]})
      value = point["asDouble"] || String.to_integer(point["asInt"])
      {name, unit, value, attrs}
    end
  end

  @tag scenario: "observability/FR-016/S4"
  test "the agent reports load, CPU modes, memory, processes, network and uptime" do
    body =
      Agent.Sampler.sample(DateTime.utc_now(),
        proc: %{net_dev: @net_dev, uptime: "12345.67 54321.00\n"}
      )

    points = points(body)
    by_name = Enum.group_by(points, &elem(&1, 0))
    cores = :erlang.system_info(:logical_processors_available)

    for {name, avg} <- [
          {"system.cpu.load_average.5m", :cpu_sup.avg5()},
          {"system.cpu.load_average.15m", :cpu_sup.avg15()}
        ] do
      assert [{^name, "{thread}", load, %{}}] = by_name[name]
      assert_in_delta load, avg / 256 / cores, 1.0
    end

    modes = by_name["system.cpu.mode.utilization"]
    assert modes != []

    for {_, "1", share, %{"cpu.mode" => mode}} <- modes do
      assert mode in ~w(user nice system wait irq softirq steal idle)
      assert share >= 0 and share <= 1
    end

    assert [{_, "By", total, %{}}] = by_name["system.memory.limit"]
    assert total > 0

    assert [{_, "{process}", processes, %{}}] = by_name["lagrange.beam.processes"]
    assert processes > 0

    assert [
             {"system.network.io", "By", 1500, %{"network.io.direction" => "receive"}},
             {"system.network.io", "By", 2700, %{"network.io.direction" => "transmit"}}
           ] = by_name["system.network.io"]

    assert [{"system.uptime", "s", 12_345.67, %{}}] = by_name["system.uptime"]

    %{"resourceMetrics" => [%{"resource" => %{"attributes" => attributes}}]} = body
    version = to_string(Application.spec(:lagrange_observability, :vsn))
    assert %{"key" => "service.version", "value" => %{"stringValue" => version}} in attributes
  end

  test "a host with no /proc files sends no network or uptime" do
    names =
      DateTime.utc_now()
      |> Agent.Sampler.sample(proc: %{net_dev: nil, uptime: nil})
      |> points()
      |> MapSet.new(&elem(&1, 0))

    refute "system.network.io" in names
    refute "system.uptime" in names
    assert "system.cpu.utilization" in names
  end

  test "the page cache is sent only when the system gives cached or buffered memory" do
    data = :memsup.get_system_memory_data()

    cache =
      DateTime.utc_now()
      |> Agent.Sampler.sample()
      |> points()
      |> Enum.filter(&(elem(&1, 0) == "system.memory.page_cache"))

    given? = is_integer(data[:cached_memory]) or is_integer(data[:buffered_memory])
    assert length(cache) == if(given?, do: 1, else: 0)
    assert Enum.all?(cache, fn {_, unit, bytes, _} -> unit == "By" and bytes >= 0 end)
  end

  @tag scenario: "observability/FR-016/S2"
  test "an outage is sent after it ends, in order", %{local: local, dir: dir} do
    down = fn _kind, _body, _seq -> {:error, :econnrefused} end
    config = Agent.config(dir: dir, send: down, cap: 4)

    for n <- 1..6 do
      Agent.enqueue(config, "metrics", Otlp.metrics([{"lagrange.test.n", "1", n * 1.0, %{}}]))
      Agent.flush(config)
    end

    assert length(Agent.buffered(config)) == 4

    Agent.flush(%{config | send: local})

    sent = collect()
    assert Enum.map(Enum.take(sent, 4), &value(&1, "lagrange.test.n")) == [3.0, 4.0, 5.0, 6.0]

    assert Enum.map(Enum.take(sent, 4), &elem(&1, 2)) ==
             Enum.sort(Enum.map(Enum.take(sent, 4), &elem(&1, 2)))

    assert [report] = Enum.drop(sent, 4)
    assert value(report, "lagrange.agent.dropped_batches") == 2
    assert Agent.buffered(config) == []

    Agent.flush(%{config | send: local})
    assert collect() == []
  end

  @tag scenario: "observability/FR-016/S3"
  test "a forwarded event is not sent twice", %{local: local, events: events, dir: dir} do
    config = Agent.config(dir: dir, send: local, events: events)
    append(events, [row("a"), row("b"), row("c")])

    Agent.forward(config)
    Agent.flush(config)
    assert ids(collect()) == ~w(a b c)

    restarted = Agent.config(dir: dir, send: local, events: events)
    append(events, [row("d")])
    Agent.forward(restarted)
    Agent.flush(restarted)
    assert ids(collect()) == ~w(d)
  end

  test "one agent forwards every repository's events file, none twice", %{
    local: local,
    events: events,
    dir: dir,
    tmp_dir: tmp
  } do
    other = Path.join(tmp, "resher.jsonl")
    File.write!(other, "")
    config = Agent.config(dir: dir, send: local, events: [events, other])
    append(events, [row("a")])
    append(other, [row("r1", %{"repo" => "resher"})])

    Agent.forward(config)
    Agent.flush(config)
    assert Enum.sort(ids(collect())) == ~w(a r1)

    append(other, [row("r2", %{"repo" => "resher"})])
    restarted = Agent.config(dir: dir, send: local, events: [events, other])
    Agent.forward(restarted)
    Agent.flush(restarted)
    assert ids(collect()) == ~w(r2)
  end

  test "a truncated buffer file is dropped and counted, not retried", %{local: local, dir: dir} do
    config = Agent.config(dir: dir, send: local)
    Agent.enqueue(config, "metrics", %{})
    [batch] = Agent.buffered(config)
    File.write!(batch.path, "{\"resourceMet")

    Agent.flush(config)

    assert Agent.buffered(config) == []
    assert [{"metrics", body, _seq}] = collect()
    assert value({"metrics", body, nil}, "lagrange.agent.dropped_batches") == 1
  end

  test "a rotated events file is forwarded from its start", %{
    local: local,
    events: events,
    dir: dir
  } do
    config = Agent.config(dir: dir, send: local, events: events)
    append(events, [row("a"), row("b")])
    Agent.forward(config)
    Agent.flush(config)
    assert ids(collect()) == ~w(a b)

    File.write!(events, "")
    append(events, [row("c")])
    Agent.forward(config)
    Agent.flush(config)
    assert ids(collect()) == ~w(c)
  end

  @tag scenario: "observability/FR-023/S3"
  test "a gate verdict is an event in the shared envelope", %{
    source: source,
    local: local,
    events: events,
    dir: dir
  } do
    verdict = row("v1", %{"kind" => "verdict", "data" => %{"gate" => "precommit"}})
    append(events, [verdict])
    config = Agent.config(dir: dir, send: local, events: events)

    Agent.forward(config)
    Agent.flush(config)
    Agent.flush(config)

    assert [event] = records(source, "event")
    assert event["envelope"] == verdict
    assert event["repo"] == "lagrange"
    assert event["lane"] == verdict["lane"]
    assert event["change"] == verdict["change"]
    assert event["source"] == source.id
  end

  test "a forwarded state row is a state record of its subject", %{
    source: source,
    local: local,
    events: events,
    dir: dir
  } do
    state =
      row("s1", %{
        "kind" => "state",
        "subject" => "openspec.change/lagrange/c1",
        "data" => %{"status" => "approved", "ticked" => 0}
      })

    append(events, [state])
    config = Agent.config(dir: dir, send: local, events: events)

    Agent.forward(config)
    Agent.flush(config)

    assert [record] = records(source, "state")
    assert record["subject"] == "openspec.change/lagrange/c1"
    assert record["value"] == %{"status" => "approved", "ticked" => 0}
    assert record["repo"] == "lagrange"
  end

  @tag scenario: "observability/FR-030/S3"
  test "an ingest without gzip still gets the batch", %{
    source: source,
    events: events,
    dir: dir
  } do
    token = source.__metadata__.token
    sender = Agent.http("http://ingest.test", token, dir: dir, req: [adapter: GzipRefused])

    config = Agent.config(dir: dir, send: sender, events: events)

    append(events, [row("g1", %{"kind" => "verdict", "data" => %{"gate" => "precommit"}})])
    Agent.forward(config)
    Agent.flush(config)

    assert [event] = records(source, "event")
    assert event["envelope"]["id"] == "g1"
    assert_received {:encoding, ["gzip"]}
    assert_received {:encoding, []}
    assert Agent.buffered(config) == []
    assert File.read(Path.join(dir, "dropped")) in [{:error, :enoent}, {:ok, "0"}]
  end

  defp collect do
    receive do
      {:sent, kind, body, seq} -> [{kind, body, seq} | collect()]
    after
      0 -> []
    end
  end

  defp value({"metrics", body, _seq}, name) do
    Enum.find_value(hd(body["resourceMetrics"])["scopeMetrics"], fn scope ->
      Enum.find_value(scope["metrics"], fn metric ->
        if metric["name"] == name do
          point = hd(metric["gauge"]["dataPoints"])
          point["asDouble"] || String.to_integer(point["asInt"])
        end
      end)
    end)
  end

  defp ids(sent) do
    for {"logs", body, _seq} <- sent,
        resource <- body["resourceLogs"],
        scope <- resource["scopeLogs"],
        log <- scope["logRecords"],
        %{"key" => "id", "value" => %{"stringValue" => id}} <-
          log["body"]["kvlistValue"]["values"],
        do: id
  end
end
