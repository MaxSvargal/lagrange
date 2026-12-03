defmodule LagrangeWeb.Shell.NoProductNameTest do
  @moduledoc """
  The kit names its events and headers after the platform (`web-shell/FR-416`).
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Plugs.BindOrganization

  @kit_lib Path.expand("../../../lib", __DIR__)
  @kept ["_axonn_known", "/_axonn/serving", ~s("_axonn")]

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

  @tag subject: "web-shell/FR-416/S3"
  test "the kit's catalogues hold none of the words the product took" do
    catalogues = Path.wildcard(Path.expand("../../../priv/gettext/**/*.{pot,po}", __DIR__))
    assert catalogues != []

    held =
      for path <- catalogues,
          msgid <- ["Planning the designs", "Check that the app builds", "Build the app"],
          File.read!(path) =~ ~s(msgid "#{msgid}"\n),
          do: {Path.basename(path), msgid}

    assert held == []
  end
end
