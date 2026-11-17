defmodule LagrangeWeb.Shell.NoProductNameTest do
  @moduledoc """
  The kit names its events and headers after the platform, and a narration
  stored under the old tool name still reads as narration (`web-shell/FR-416`).
  """
  use Lagrange.Platform.DataCase, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest, only: [rendered_to_string: 1]

  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Plugs.BindOrganization
  alias LagrangeWeb.Shell.UI.Dialog
  alias LagrangeWeb.Shell.Wording

  @kit_lib Path.expand("../../../lib", __DIR__)
  @kept ["_axonn_known", "/_axonn/serving", ~s("_axonn"), "mcp__axonn__say"]

  @tag subject: "web-shell/FR-416/S1"
  test "the kit's sources name axonn only in the persisted reads and the upgrader" do
    lines =
      for path <- Path.wildcard(Path.join(@kit_lib, "**/*.{ex,exs,heex,js,mjs,ts}")),
          not String.starts_with?(Path.relative_to(path, @kit_lib), "mix/tasks/"),
          line <- path |> File.read!() |> String.split("\n"),
          String.contains?(String.downcase(line), "axonn"),
          not Enum.any?(@kept, &String.contains?(line, &1)),
          do: {Path.relative_to(path, @kit_lib), line}

    assert lines == []
  end

  @tag subject: "web-shell/FR-416/S2"
  test "a dialog opened on mount dispatches lagrange:show-modal" do
    assigns = %{}

    html =
      rendered_to_string(~H"""
      <Dialog.dialog_content id="d" open>body</Dialog.dialog_content>
      """)

    assert html =~ "lagrange:show-modal"
    refute html =~ "axonn"
  end

  @tag subject: "web-shell/FR-416/S2"
  test "a refused binding carries x-lagrange-binding-error" do
    tenant = Generators.Tenancy.active_tenant()
    {stranger, _} = Generators.Accounts.confirmed_user()

    conn =
      Plug.Test.conn(:get, "/")
      |> Plug.Test.init_test_session(%{"tenant_id" => tenant.id})
      |> Plug.Conn.assign(:current_user, stranger)
      |> BindOrganization.call([])

    assert conn.status == 403
    assert Plug.Conn.get_resp_header(conn, "x-lagrange-binding-error") == ["not_a_member"]
    assert Plug.Conn.get_resp_header(conn, "x-axonn-binding-error") == []
  end

  @tag subject: "web-shell/FR-416/S4"
  test "a stored mcp__axonn__say and a new product-named call both read as narration" do
    assert Wording.narration_tool() == "mcp__fixture__say"
    assert Wording.narration?("mcp__axonn__say")
    assert Wording.narration?("mcp__fixture__say")
  end
end
