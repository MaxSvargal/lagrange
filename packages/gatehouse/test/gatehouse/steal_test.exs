defmodule Gatehouse.StealTest do
  # protects: testing/FR-12272 a gate's verdict row holds the percent of the host's
  # CPU time the provider took over the last ten minutes, a row of a seat's run and a
  # host that counts no steal hold none
  use ExUnit.Case, async: true

  alias Gatehouse.{Steal, Verdicts}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    Gatehouse.Config.put_scoped(:proc, dir)
    Gatehouse.Config.put_scoped(:env, %{"XDG_STATE_HOME" => dir})
  end

  defp stat!(dir, busy, stolen),
    do: File.write!(Path.join(dir, "stat"), "cpu  #{busy} 0 0 0 0 0 0 #{stolen} 0 0\n")

  defp ago(minutes), do: DateTime.add(DateTime.utc_now(), -minutes * 60)

  defp row!(dir, verdict) do
    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    {_, 0} = System.cmd("git", ~w(init -q), cd: repo)
    :ok = Verdicts.record(repo, Map.merge(%{tree: "t", gate: "prepush", status: "ok"}, verdict))
    repo |> Verdicts.all() |> List.last()
  end

  @tag scenario: "testing/FR-12272/S1"
  test "a verdict row holds the percent stolen over the last ten minutes", %{tmp_dir: dir} do
    stat!(dir, 0, 0)
    Steal.note(Steal.file(), ago(60))
    stat!(dir, 1000, 1000)
    Steal.note(Steal.file(), ago(10))
    stat!(dir, 1700, 1300)

    assert row!(dir, %{})["steal"] == 30.0
    refute Map.has_key?(row!(dir, %{seat: "130"}), "steal")
  end

  @tag scenario: "testing/FR-12272/S2"
  test "no reading of the last twenty minutes or no steal column leaves it out", %{tmp_dir: dir} do
    stat!(dir, 0, 0)
    Steal.note(Steal.file(), ago(60))
    stat!(dir, 1700, 1300)
    refute Map.has_key?(row!(dir, %{}), "steal")

    File.write!(Path.join(dir, "stat"), "cpu  9 9 9 9 9 9 9\n")
    assert Steal.note(Steal.file()) == []
  end

  @tag scenario: "testing/FR-12272/S3"
  test "readings of an earlier boot and of the day before go", %{tmp_dir: dir} do
    file = Path.join(dir, "kept.tsv")
    stat!(dir, 10, 0)
    Steal.note(file, ago(25 * 60))
    stat!(dir, 9000, 900)
    Steal.note(file, ago(20))
    assert length(Steal.note(file, ago(15))) == 2

    stat!(dir, 80, 20)
    assert [{_, 100, 20}] = Steal.note(file)
  end

  @tag scenario: "testing/FR-12272/S1"
  test "a gate run takes a reading as it starts", %{tmp_dir: dir} do
    stat!(dir, 80, 20)
    Gatehouse.Gates.run([])
    assert File.read!(Steal.file()) =~ "\t100\t20\n"
  end
end
