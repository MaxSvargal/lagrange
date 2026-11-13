defmodule Mix.Tasks.Gatehouse.MetricsTest do
  # protects: mix gatehouse.metrics prints the weekly report against its targets, exits 0 on a miss, only tightens a target without a change, keeps thin weeks ratio-free and reports several checkouts (verification/FR-1134)
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.HistoryFixture

  @monday ~D[2026-11-02]

  defp at(day, minute) do
    @monday
    |> Date.add(day)
    |> DateTime.new!(~T[00:00:00], "Etc/UTC")
    |> DateTime.add(minute * 60)
    |> DateTime.to_iso8601()
  end

  # Lands `count` lanes on the day `day` from the week's Monday, each
  # `lead` minutes from its first commit to its merge.
  defp lands!(root, prefix, day, count, lead) do
    for i <- 1..count do
      merged = 600 + i * 60
      land!(root, "lane/#{prefix}#{i}", at(day, merged - lead), at(day, merged))
    end
  end

  defp ev(kind, data, extra) do
    Map.merge(
      %{
        "v" => 1,
        "id" => "e#{System.unique_integer([:positive])}",
        "at" => at(1, 600),
        "lane" => "lane/x",
        "actor" => "subagent",
        "ctx" => "env",
        "kind" => kind,
        "data" => data
      },
      extra
    )
  end

  defp events!(root, events) do
    path = Gatehouse.Events.path(root)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Enum.map(events, &[JSON.encode!(&1), "\n"]), [:append])
  end

  defp targets!(root, rows) do
    path = Path.join(root, "metrics.tsv")
    File.write!(path, rows)
    path
  end

  defp metrics(args) do
    capture_io(fn ->
      Mix.Tasks.Gatehouse.Metrics.run(
        ["--no-ingest", "--week", "2026-W45", "--base", "main"] ++ args
      )
    end)
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1134/S1"
  test "a missed target does not fail", %{tmp_dir: root} do
    repo!(root, at(-30, 0))
    [l1, l2, l3, l4 | _] = lands!(root, "a", 0, 10, 30)

    events!(
      root,
      for {sha, status} <- [{l1, "ok"}, {l2, "failed"}, {l3, "ok"}, {l4, "failed"}] do
        ev("gate_step", %{"gate" => "prepush", "step" => "test", "status" => status}, %{
          "sha" => sha
        })
      end
    )

    path = targets!(root, "escaped_per_10\tlower\t1.0\tthis-change\n")
    out = metrics(["--repo", root, "--targets", path])

    assert out =~ ~r/escaped per 10 landings\s+2\.0\s+target 1\.0\s+MISSED/
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1134/S2"
  test "targets only tighten without a change", %{tmp_dir: root} do
    repo!(root, at(-30, 0))

    for {lead, day} <- [{50, -21}, {45, -14}, {55, -7}, {40, 0}],
        do: lands!(root, "w#{-day}-", day, 5, lead)

    path = targets!(root, "lead_time_median\tlower\t60\tthis-change\n")
    metrics(["--repo", root, "--targets", path, "--write"])
    assert File.read!(path) =~ "lead_time_median\tlower\t55\tthis-change\n"

    assert_raise Mix.Error, ~r/lead_time_median needs --change/, fn ->
      metrics(["--raise", "lead_time_median", "70", "--targets", path])
    end

    metrics(["--raise", "lead_time_median", "70", "--change", "some-change", "--targets", path])
    assert File.read!(path) =~ "lead_time_median\tlower\t70\tsome-change\n"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1134/S2"
  test "raising a metric with no row names the targets file, not a module attribute", %{
    tmp_dir: root
  } do
    path = targets!(root, "lead_time_median\tlower\t60\tthis-change\n")

    error =
      assert_raise Mix.Error, fn ->
        metrics(["--raise", "no_such_metric", "70", "--change", "some-change", "--targets", path])
      end

    assert error.message == "metrics: --raise no_such_metric: no such row in the targets file"
    assert File.read!(path) == "lead_time_median\tlower\t60\tthis-change\n"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1134/S3"
  test "a thin week and the data line", %{tmp_dir: root} do
    repo!(root, at(-30, 0))
    lands!(root, "t", 0, 3, 30)

    rows =
      for i <- 1..100 do
        ctx = if i <= 20, do: "inferred", else: "env"

        ev("wait", %{"on" => "heavy_run", "ms" => 1000}, %{
          "id" => "w#{i}",
          "ctx" => ctx,
          "test" => i > 90
        })
      end

    gone = for i <- 87..90, do: "w#{i}"
    events!(root, rows ++ [ev("exclude", %{"ids" => gone, "reason" => "fixture"}, %{})])
    out = metrics(["--repo", root, "--targets", Path.join(root, "none.tsv")])

    assert out =~ ~r/USD per accepted task\s+3 landings/
    assert out =~ ~r/lead time median \(min\)\s+3 landings/

    assert out =~
             ~r/events 86; .*actor inferred 23%; .*excluded 4; test rows skipped 10;/
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1134/S4"
  test "several repositories", %{tmp_dir: root} do
    [a, b] = for name <- ~w(a b), do: Path.join(root, name)

    for {repo, count} <- [{a, 6}, {b, 4}] do
      File.mkdir_p!(repo)
      repo!(repo, at(-30, 0))
      lands!(repo, "l", 0, count, 30)
    end

    out = metrics(["--repo", a, "--repo", b, "--targets", Path.join(root, "none.tsv")])

    assert out =~ ~r/\s+a\s+b\s+total\n/
    assert out =~ ~r/landings\s+6\s+4\s+10\n/

    for repo <- [a, b],
        do: assert([_] = Gatehouse.Events.read(repo, with_test: true, kind: "metrics_week"))

    json = JSON.decode!(metrics(["--repo", a, "--repo", b, "--json"]))
    assert %{"landings" => 10, "values" => %{"lead_time_median" => 30.0}} = json["total"]
    assert for(r <- json["repos"], do: {r["name"], r["landings"]}) == [{"a", 6}, {"b", 4}]
  end
end
