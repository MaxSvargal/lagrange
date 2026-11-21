defmodule Gatehouse.GateSlotOffloadTest do
  use ExUnit.Case, async: true

  # protects: gates/FR-068, a precommit offload that takes its host from the seats the heavy router reads, by seat name
  # or repository, still takes a host address and names the row to write instead, and stays local naming a seat it cannot find

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @source Path.expand("../../priv/mix/gate_slot.exs", __DIR__)

  defp repo(dir, handback) do
    app = Path.join(dir, "app")
    File.mkdir_p!(app)
    File.write!(Path.join(app, ".gatehouse.exs"), "[handback: #{inspect(handback)}]\n")
    app
  end

  defp seats_file(dir, body) do
    path = Path.join(dir, "seats.exs")
    File.write!(path, body)
    path
  end

  # `Offload.plan/1` as the alias reads it in `app`, with the seats file at `seats`.
  defp plan(app, seats) do
    code = """
    Code.require_file(#{inspect(@source)})
    plan = Gatehouse.GateSlot.Offload.plan(offload: true)
    IO.puts("plan " <> inspect(plan && plan |> Map.take([:host, :repo, :remote]) |> Enum.sort()))
    """

    {out, 0} =
      System.cmd("elixir", ["-e", code],
        cd: app,
        stderr_to_stdout: true,
        env: [
          {"GATEHOUSE_HEAVY_SEATS", seats},
          {"GATEHOUSE_LOCAL_ONLY", nil}
        ]
      )

    out
  end

  @tag scenario: "gates/FR-068/S1"
  test "gates/FR-068/S1 a seat from the user's seats file", %{tmp_dir: dir} do
    app = repo(dir, seat: "loop")
    seats = seats_file(dir, ~s|[{"app", [loop: [host: "loop.example", remote: "origin"]]}]|)

    out = plan(app, seats)

    assert out =~ ~s|plan [host: "loop.example", remote: "origin", repo: "app"]|
    refute out =~ "gate slot:"
  end

  @tag scenario: "gates/FR-068/S1"
  test "gates/FR-068/S1 a seat is found by name before the repository's", %{tmp_dir: dir} do
    app = repo(dir, seat: "other", repo: "app")

    seats =
      seats_file(
        dir,
        ~s|[{"app", [loop: [host: "loop.example"], other: [host: "other.example"]]}]|
      )

    assert plan(app, seats) =~ ~s|host: "other.example"|
  end

  @tag scenario: "gates/FR-068/S2"
  test "gates/FR-068/S2 an address still works and is reported once", %{tmp_dir: dir} do
    app = repo(dir, host: "loop@192.0.2.10", repo: "app")

    out = plan(app, Path.join(dir, "none.exs"))

    assert out =~ ~s|plan [host: "loop@192.0.2.10", remote: "server", repo: "app"]|
    assert out =~ ~s|{"app", [loop: [host: "loop@192.0.2.10", remote: "server"]]}|
    assert length(String.split(out, "gate slot:")) == 2
  end

  @tag scenario: "gates/FR-068/S2"
  test "gates/FR-068/S2 a host name is not reported", %{tmp_dir: dir} do
    app = repo(dir, host: "loop@loop.example", repo: "app")
    refute plan(app, Path.join(dir, "none.exs")) =~ "gate slot:"
  end

  @tag scenario: "gates/FR-068/S3"
  test "gates/FR-068/S3 no seat, no move, and the seat is named as not found", %{tmp_dir: dir} do
    app = repo(dir, seat: "loop")

    out = plan(app, Path.join(dir, "none.exs"))

    assert out =~ "plan nil"
    assert out =~ "seat `loop`"
  end
end
