# protects: deployment/FR-2023, the lane gate refuses a prepush or the full suite with exit 77 before any seat unless
# the request carries a grant holder
defmodule LagrangeHost.LoopHostLaneGateGrantTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gate Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-lane-gate")

  # The entry with no settings file: a request it does not refuse for the grant ends at the missing settings, exit 2.
  defp gate(dir, args) do
    System.cmd("bash", [@gate, "demo" | args],
      stderr_to_stdout: true,
      env: [{"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "absent.env")}]
    )
  end

  defp spec(records) do
    records
    |> Enum.map_join(&(&1 <> <<0>>))
    |> Base.encode64()
    |> String.replace(["+", "/"], fn
      "+" -> "-"
      "/" -> "_"
    end)
  end

  defp refused?({out, status}),
    do: status == 77 and out =~ "prepush=skipped" and out =~ "the train runs the one prepush"

  defp let_through?({out, 2}), do: out =~ "absent.env"
  defp let_through?(_other), do: false

  @tag scenario: "deployment/FR-2023/S1"
  test "a prepush or the full-suite step with no grant exits 77 before any seat", %{tmp_dir: dir} do
    assert refused?(gate(dir, ["prepush"]))
    assert refused?(gate(dir, ["prepush", "--class", "main"]))
    assert refused?(gate(dir, ["step:gatehouse.lanes", "--wait"]))
    assert refused?(gate(dir, ["prepush", "--grant=lane"]))
    assert let_through?(gate(dir, ["precommit"]))
    assert let_through?(gate(dir, ["step:format"]))
  end

  @tag scenario: "deployment/FR-2023/S2"
  test "a granted prepush is not refused for the grant", %{tmp_dir: dir} do
    for by <- ~w(loop-train loop-verdict orchestrator person) do
      assert let_through?(gate(dir, ["prepush", "--grant=#{by}", "--class=main"]))
    end

    assert let_through?(
             gate(dir, ["prepush", "--wait", "--grant=orchestrator", "--commit=abcdef0"])
           )
  end

  @tag scenario: "deployment/FR-2023/S3"
  test "a mix gate for the full suite sent by an agent needs the grant in its spec", %{
    tmp_dir: dir
  } do
    agent = ["c:.", "h:abc", "e:GATEHOUSE_ACTOR=agent"]

    for args <- [
          ["a:gatehouse.lanes"],
          ["a:test.lanes", "a:--full"],
          ["a:prepush"],
          ["a:gatehouse.run", "a:prepush"]
        ] do
      assert refused?(gate(dir, ["mix:" <> spec(agent ++ args)])), inspect(args)
    end

    granted = agent ++ ["e:GATEHOUSE_PREPUSH_BY=loop-verdict", "a:gatehouse.lanes"]
    assert let_through?(gate(dir, ["mix:" <> spec(granted)]))

    assert let_through?(
             gate(dir, ["mix:" <> spec(agent ++ ["a:gatehouse.lanes", "a:--set", "a:contracts"])])
           )

    assert let_through?(gate(dir, ["mix:" <> spec(agent ++ ["a:test", "a:test/a_test.exs"])]))
    assert let_through?(gate(dir, ["mix:" <> spec(["c:.", "h:abc", "a:prepush"])]))
  end
end
