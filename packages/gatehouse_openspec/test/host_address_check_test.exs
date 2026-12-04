defmodule Gatehouse.OpenSpec.HostAddressCheckTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [git: 2, git_init: 1, messages: 1, put: 3]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Gatehouse.OpenSpec.HostAddresses

  defp staged(root, body) do
    git_init(root)
    put(root, ".gatehouse.exs", body)
    git(root, ~w(add .gatehouse.exs))
    HostAddresses.findings(root)
  end

  @tag scenario: "coding-loop/FR-703/S1"
  test "an address in the settings is refused", %{tmp_dir: root} do
    assert [finding] = staged(root, ~s([\n  handback: [host: "dev1@10.0.0.5"]\n]))
    assert finding.line == 2
    assert [message] = messages([finding])
    assert message =~ ".gatehouse.exs"
    assert message =~ "mix lagrange.loop hosts add NAME dev1@10.0.0.5 --dir PATH"
  end

  @tag scenario: "coding-loop/FR-703/S1"
  test "a host name passes", %{tmp_dir: root} do
    assert [] =
             staged(root, ~s([handback: [host: "dev1"], loop: [staging: [host: "dev-server"]]]))
  end
end
