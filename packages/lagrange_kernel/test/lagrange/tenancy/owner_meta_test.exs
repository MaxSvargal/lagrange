defmodule Lagrange.Tenancy.OwnerMetaTest do
  @moduledoc """
  A job inserted under a test carries `lagrange_owner` and runs as its test
  (`platform/FR-274/S1`).
  """
  use Lagrange.Platform.DataCase, async: true

  defp conf, do: Oban.Config.new(repo: Repo, engine: Lagrange.Tenancy.FairEngine)

  defp text(pid), do: pid |> :erlang.pid_to_list() |> List.to_string()

  defp adopted_by(meta) do
    test = self()

    spawn(fn ->
      LagrangeTestKit.Owner.handle_event([:oban, :job, :start], %{}, %{job: %{meta: meta}}, nil)
      send(test, {:owner, LagrangeTestKit.Owner.owner_of(self())})
    end)

    assert_receive {:owner, owner}
    owner
  end

  @tag subject: "platform/FR-274/S1"
  test "a new job carries lagrange_owner and keeps its owner" do
    owner = Lagrange.Owner.lookup()
    assert is_pid(owner)

    {:ok, job} =
      Oban.Engine.insert_job(conf(), Oban.Job.new(%{}, worker: "Probe", queue: "owner_meta"), [])

    assert job.meta["lagrange_owner"] == text(owner)

    assert for({key, _} <- job.meta, String.ends_with?(key, "_owner"), do: key) == [
             "lagrange_owner"
           ]

    assert adopted_by(job.meta) == owner
    assert adopted_by(%{"other_owner" => text(owner)}) == nil
  end
end
