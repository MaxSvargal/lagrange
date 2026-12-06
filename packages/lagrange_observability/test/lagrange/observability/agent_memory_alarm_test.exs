defmodule Lagrange.Observability.AgentMemoryAlarmTest do
  @moduledoc "The agent reports its machine's memory alarm (`observability/FR-032`)."
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Observability.Agent

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup_all do
    Mix.ensure_application!(:os_mon)
    Agent.Sampler.start()
  end

  @tag scenario: "observability/FR-032/S1"
  test "a raised alarm is a metric", %{tmp_dir: tmp} do
    test = self()

    config =
      Agent.config(
        dir: Path.join(tmp, "state"),
        filesystems: [],
        send: fn kind, body, _seq ->
          send(test, {:sent, kind, body})
          :ok
        end,
        alarms: fn ->
          if Process.get(:interval) in [2, 3],
            do: [{:system_memory_high_watermark, []}],
            else: []
        end
      )

    run = System.unique_integer([:positive])
    Logger.metadata(alarm_run: run)

    log =
      capture_log([metadata: [:alarm_run]], fn ->
        for interval <- 1..5 do
          Process.put(:interval, interval)
          Agent.tick(config, DateTime.utc_now())
        end
      end)

    readings =
      for {:sent, "metrics", body} <- collect(),
          reading = value(body, "system.memory.alarm"),
          reading != nil,
          do: reading

    assert readings == [0, 1, 1, 0, 0]
    assert length(Regex.scan(~r/alarm_run=#{run} .*memory alarm raised/, log)) == 1
    assert length(Regex.scan(~r/alarm_run=#{run} .*memory alarm cleared/, log)) == 1
  end

  defp collect do
    receive do
      {:sent, _kind, _body} = sent -> [sent | collect()]
    after
      0 -> []
    end
  end

  defp value(body, name) do
    Enum.find_value(hd(body["resourceMetrics"])["scopeMetrics"], fn scope ->
      Enum.find_value(scope["metrics"], fn metric ->
        if metric["name"] == name do
          point = hd(metric["gauge"]["dataPoints"])
          point["asDouble"] || String.to_integer(point["asInt"])
        end
      end)
    end)
  end
end
