defmodule MyApp.NotesTest do
  use MyApp.DataCase, async: true

  @admin %{id: "starter-admin", platform_admin?: true}

  defp scope(name) do
    {:ok, tenant} = Lagrange.Tenancy.provision_tenant(name, actor: @admin)
    {:ok, tenant} = Lagrange.Tenancy.activate_tenant(tenant, actor: @admin)
    {:ok, scope} = Lagrange.Scope.for_tenant(tenant, actor: @admin)
    scope
  end

  test "a note is read only in the organization that wrote it" do
    mine = scope("mine")
    theirs = scope("theirs")

    note = MyApp.Notes.create_note!("Buy milk.", scope: mine)

    assert [%{id: id}] = MyApp.Notes.list_notes!(scope: mine)
    assert id == note.id
    assert [] = MyApp.Notes.list_notes!(scope: theirs)
  end
end
