defmodule LagrangeHost.LoopHostSessionStoreTest do
  # protects: deployment/FR-1672 the loop_host role makes one session store
  # for a pool of more than one account, the owner's with the loop group,
  # set-group-ID and mode 2770, in the first checkout's loop root, and moves
  # or links no account's projects directory.
  use ExUnit.Case, async: true

  @role Path.join(LagrangeHost.package_roles(), "loop_host")

  @tag scenario: "deployment/FR-1672/S1"
  test "the role makes the store 2770 with the loop group and touches no account's projects" do
    tasks = File.read!(Path.join(@role, "tasks/sessions.yml"))
    account = File.read!(Path.join(@role, "tasks/account.yml"))

    assert tasks =~ ~s(mode: "2770")
    assert tasks =~ ~s(group: "{{ lagrange_loop_group }}")
    assert tasks =~ ~s(owner: "{{ lagrange_acct_uid }}")
    assert tasks =~ "/_loop/sessions"
    refute tasks =~ ~r/projects|ln -s|state: link/
    assert account =~ ~r/include_tasks:\n\s+file: sessions\.yml\n/
    assert account =~ "lagrange_acct_claude | length > 1"
  end
end
