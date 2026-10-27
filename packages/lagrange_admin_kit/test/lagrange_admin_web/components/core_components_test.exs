defmodule LagrangeAdminWeb.CoreComponentsTest do
  # guards: the admin pages' shared components
  @moduledoc """
  The shared admin components render the markup the pages wrote by hand.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- the shared admin components render the pages' markup

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.CoreComponents

  defp html(rendered), do: rendered |> rendered_to_string() |> LazyHTML.from_fragment()

  defp one(doc, selector) do
    assert [node] = doc |> LazyHTML.query(selector) |> Enum.to_list()
    node
  end

  defp attribute(node, name), do: node |> LazyHTML.attribute(name) |> List.first()
  defp text(node), do: node |> LazyHTML.text() |> String.trim()
  defp count(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count()

  describe "card/1" do
    @tag subject: "LagrangeAdminWeb.CoreComponents/a-titled-section-card-with-its-body"
    test "a titled section card with its body's classes" do
      assigns = %{}

      doc =
        html(~H"""
        <.card id="figures" title="Figures" title_class="text-base" body_class="text-sm">
          <p>body</p>
        </.card>
        """)

      card = one(doc, "section#figures.card.bg-base-100.shadow-sm")
      assert attribute(card, "id") == "figures"

      assert doc |> one("section > div.card-body.text-sm > h2.card-title.text-base") |> text() ==
               "Figures"

      assert doc |> one("div.card-body > p") |> text() == "body"
    end

    @tag subject: "LagrangeAdminWeb.CoreComponents/another-tag-and-no-heading-without-a"
    test "another tag, and no heading without a title" do
      assigns = %{}
      doc = html(~H|<.card tag="article" data-lane="1">
  <p>body</p>
</.card>|)

      card = one(doc, "article.card")
      assert attribute(card, "data-lane") == "1"
      assert count(doc, "h2") == 0
    end
  end

  @tag subject: "LagrangeAdminWeb.CoreComponents/page-header-1-puts-the-title-in"
  test "page_header/1 puts the title in an h1 with its id, then the rest" do
    assigns = %{}

    doc =
      html(~H"""
      <.page_header title="Acme" id="tenant-name" class="space-y-1">
        <p id="meta">meta</p>
      </.page_header>
      """)

    assert doc |> one("header.space-y-1 > h1#tenant-name.text-2xl.font-semibold") |> text() ==
             "Acme"

    assert doc |> one("header > h1 + p#meta") |> text() == "meta"
  end

  describe "status_badge/1" do
    @tag subject: "LagrangeAdminWeb.CoreComponents/the-state-s-tone-ghost-for-a"
    test "the state's tone, ghost for a neutral one, the state as its text" do
      assigns = %{}

      doc =
        html(~H"""
        <.status_badge state={:active} class="badge-sm" id="a" />
        <.status_badge state={:provisioning} id="b" />
        <.status_badge state={:failed} id="c">Execution failed</.status_badge>
        <.status_badge state={:paused} id="d" />
        """)

      assert doc |> one("span#a.badge.badge-success.badge-sm") |> text() == "active"
      assert doc |> one("span#b.badge.badge-ghost") |> text() == "provisioning"
      assert doc |> one("span#c.badge.badge-error") |> text() == "Execution failed"
      assert doc |> one("span#d.badge.badge-warning") |> text() == "paused"
    end
  end

  @tag subject: "LagrangeAdminWeb.CoreComponents/modal-1-is-an-open-dialog-around"
  test "modal/1 is an open dialog around its box" do
    assigns = %{}

    doc =
      html(~H"""
      <.modal id="restore-dialog" box_class="max-w-2xl" aria-labelledby="t">
        <h3 id="t">Restore</h3>
      </.modal>
      """)

    dialog = one(doc, "div#restore-dialog.modal.modal-open[role=dialog]")
    assert attribute(dialog, "aria-labelledby") == "t"
    assert doc |> one("div.modal > div.modal-box.max-w-2xl > h3#t") |> text() == "Restore"
  end

  describe "table/1" do
    @tag subject: "LagrangeAdminWeb.CoreComponents/keeps-the-generators-zebra-table-by-default"
    test "keeps the generators' zebra table by default" do
      assigns = %{rows: [%{name: "a"}]}

      doc =
        html(~H"""
        <.table id="rows" rows={@rows}>
          <:col :let={row} label="Name">{row.name}</:col>
        </.table>
        """)

      assert count(doc, "table.table.table-zebra:not([id]) > tbody#rows > tr > td") == 1
    end

    @tag subject: "LagrangeAdminWeb.CoreComponents/carries-the-table-s-id-and-class"
    test "carries the table's id and class, each row's and cell's attributes" do
      assigns = %{rows: [%{role: "coder", runs: 3}, %{role: "planner", runs: 1}]}

      doc =
        html(~H"""
        <.table
          id="role-figures-rows"
          table_id="role-figures"
          class="table table-sm"
          rows={@rows}
          row_attrs={&%{"data-role" => &1.role}}
        >
          <:col :let={row} label="Role">{row.role}</:col>
          <:col :let={row} label="Runs" attrs={%{"data-figure" => "runs"}} th_attrs={%{"title" => "n"}}>
            {row.runs}
          </:col>
          <:col :let={row} :if={false} label="Hidden">{row.role}</:col>
        </.table>
        """)

      one(doc, "table#role-figures.table.table-sm:not(.table-zebra) > tbody#role-figures-rows")
      assert count(doc, "th") == 2
      assert doc |> one("th[title=n]") |> text() == "Runs"
      assert doc |> one("tr[data-role=coder] td[data-figure=runs]") |> text() == "3"
      assert count(doc, "tr[data-role=planner] td") == 2
    end

    @tag subject: "LagrangeAdminWeb.CoreComponents/shows-the-empty-row-when-there-are"
    test "shows the empty row when there are no rows, and not otherwise" do
      assigns = %{rows: []}

      empty =
        html(~H"""
        <.table id="rows" rows={@rows}>
          <:col :let={row} label="Name">{row}</:col>
          <:empty>Nothing yet.</:empty>
        </.table>
        """)

      assert empty |> one("tbody td[colspan='1']") |> text() == "Nothing yet."

      assigns = %{rows: ["a"]}

      full =
        html(~H"""
        <.table id="rows" rows={@rows}>
          <:col :let={row} label="Name">{row}</:col>
          <:empty>Nothing yet.</:empty>
        </.table>
        """)

      refute full |> LazyHTML.text() =~ "Nothing yet."
    end
  end
end
