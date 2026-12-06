defmodule Lagrange.Platform.Test.SettleScopeTest do
  @moduledoc "`Lagrange.Platform.Test.settle/1` counts and runs only the calling test's jobs, and reports a committed job that carries no owner (`testing/FR-076`)."
  use Lagrange.Platform.DataCase,
    async: false,
    reason: "commits Oban jobs every sandboxed test would see"

  import ExUnit.CaptureIO

  alias Lagrange.Platform.Test.CommittedJob
  alias Lagrange.Platform.Test.SettleTest.Hop
  alias Lagrange.Platform.Test.SettleTest.Loop

  defp args do
    reply = self() |> :erlang.term_to_binary() |> Base.encode64()
    %{"hops" => 0, "reply" => reply}
  end

  @tag subject: "Lagrange.Platform.Test.settle/foreign-job-not-counted"
  test "testing/FR-076/S4: another test's committed job is neither run nor counted" do
    foreign = CommittedJob.commit(Hop, :effects, %{"lagrange_owner" => "<0.1.0>"}, args())
    {:ok, own} = Oban.insert(Hop.new(args()))

    assert :ok = Lagrange.Platform.Test.settle(deadline_ms: 0)
    assert Repo.reload!(own).state == "completed"
    assert Repo.get!(Oban.Job, foreign).state == "available"
  end

  @tag subject: "Lagrange.Platform.Test.settle/unattributed-job-reported"
  test "testing/FR-076/S7: an owner-less committed job is reported, not failed" do
    id = CommittedJob.commit(Hop, :effects, %{}, args())

    output = capture_io(fn -> assert :ok = Lagrange.Platform.Test.settle() end)

    assert output =~ "unattributed job: effects #{inspect(Hop)} #{id}"
    assert Repo.get!(Oban.Job, id).state == "available"
  end

  @tag subject: "Lagrange.Platform.Test.settle/job-that-never-finishes"
  test "testing/FR-076/S3: a job that never finishes is named" do
    {:ok, _} = Oban.insert(Loop.new(%{}))

    assert_raise RuntimeError, ~r/:effects \(#{inspect(Loop)}\)/, fn ->
      Lagrange.Platform.Test.settle(deadline_ms: 200)
    end
  end
end
