# protects: a repository row's forward_key is a key file's path, accepted by the declaration check (deployment/FR-455)
defmodule LagrangeHost.LoopForwardKeyRowTest do
  use ExUnit.Case, async: true

  @tag scenario: "deployment/FR-455/S2"
  test "a row's forward_key passes the credential refusal" do
    row = %{
      "name" => "lagrange",
      "branch" => "main",
      "forward" => "gate@check:/srv/git/lagrange.git",
      "forward_key" => "/etc/lagrange/check-host.key"
    }

    assert {:ok, %{repos: [^row]}} =
             LagrangeHost.LoopRows.check(%{"name" => "dev1"}, nil, [row], [], "loop.yml")
  end
end
