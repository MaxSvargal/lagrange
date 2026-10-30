defmodule LagrangeWeb.Shell.Settings.MembersTest do
  use ExUnit.Case, async: true
  # guards: every member is shown by address, and your own row says it removes you

  alias LagrangeWeb.Shell.Settings.Members

  @tag subject: "LagrangeWeb.Shell.Settings.Members/members-addresses-your-own-row"
  test "members are addresses, and your own row says so" do
    assert Members.member_identity(%{user: nil}) == "This account is no longer readable"
    assert Members.member_identity(%{user: %{email: "a@b.c"}}) == "a@b.c"

    entry = %{membership: %{id: "m1", user_id: "u1"}}
    assert Members.remove_label(entry, "u1") == "Remove yourself"
    assert Members.remove_label(entry, "u2") == "Remove"
    assert Members.removal_confirmation(entry, "m1") =~ "Nothing you made is deleted."
    assert Members.removal_confirmation(entry, nil) == nil
  end

  @tag subject: [
         "LagrangeWeb.Shell.Settings.Members/founder-own-row-offers-no-removal",
         "studio/FR-027/S5"
       ]
  test "the founder's own row offers no removal; an invited member's does" do
    entry = %{membership: %{id: "m1", user_id: "u1"}}

    refute Members.removable?(entry, "u1", "u1")
    assert Members.removable?(entry, "u1", "u2")
    assert Members.removable?(entry, "u1", nil)
    assert Members.removable?(entry, "u2", "u2")
  end
end
