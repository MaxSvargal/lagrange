defmodule Gatehouse.CiSeatTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1650 and testing/FR-1651, a gate run asks no ci seat it cannot reach

  import ExUnit.CaptureIO

  alias Gatehouse.HeavyRun.Remote

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup do
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_LOCAL_ONLY" => nil})
    :ok
  end

  defp root(dir, host) do
    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      inspect(ci: [seats: [check: [host: host, repo: "lagrange"]]])
    )

    dir
  end

  @tag scenario: "testing/FR-1650/S1"
  test "a ci seat on this machine is the local seat", %{tmp_dir: dir} do
    assert Remote.ci_seats(root(dir, "loop@127.0.0.1")) == []
  end

  @tag scenario: "testing/FR-1651/S1"
  test "an alias that resolves nowhere is dropped with one line", %{tmp_dir: dir} do
    root = root(dir, "check.invalid")
    out = capture_io(fn -> assert Remote.ci_seats(root) == [] end)

    assert out =~ "ci seat check: host check.invalid does not resolve", out
  end

  test "a seat that resolves stays", %{tmp_dir: dir} do
    assert [%{name: "check", host: "loop@192.0.2.10"}] =
             Remote.ci_seats(root(dir, "loop@192.0.2.10"))
  end
end
