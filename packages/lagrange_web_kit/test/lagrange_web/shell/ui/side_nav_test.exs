defmodule LagrangeWeb.Shell.UI.SideNavTest do
  @moduledoc """
  What `LagrangeWeb.Shell.UI.SideNav` owes a reader who cannot see it.

  These assert the structure a screen reader walks -- the landmark, the group
  heading naming its own list, the one current entry -- and never a class
  string. The appearance is the caller's to change; the nesting is not.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- the side navigation is a named landmark with exactly one current entry

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.UI.SideNav

  describe "side_nav/1" do
    @tag subject: "LagrangeWeb.Shell.UI.SideNav/navigation-landmark-carrying-name-given"
    test "is a navigation landmark carrying the name it was given" do
      html =
        render_component(&SideNav.side_nav/1, %{
          label: "Sessions",
          inner_block: slot("entries")
        })

      assert html =~ ~s(<nav)
      assert html =~ ~s(aria-label="Sessions")
      assert html =~ ~s(data-part="side-nav")
    end

    @tag subject: "LagrangeWeb.Shell.UI.SideNav/draws-mark-only-when-asked"
    test "draws the one mark only when asked" do
      plain = render_component(&SideNav.side_nav/1, %{id: "nav", inner_block: slot("entries")})

      marked =
        render_component(&SideNav.side_nav/1, %{
          id: "nav",
          mark: true,
          inner_block: slot("entries")
        })

      refute plain =~ "side-nav-mark"
      assert [_one] = Regex.scan(~r/data-part="side-nav-mark"/, marked)
      assert marked =~ ~s(id="nav-mark")
    end
  end

  describe "side_nav_group/1" do
    @tag subject: "LagrangeWeb.Shell.UI.SideNav/labels-own-list-heading"
    test "labels its own list by its heading" do
      html =
        render_component(&SideNav.side_nav_group/1, %{
          id: "project-7",
          label: "Marketing site",
          inner_block: slot("entries")
        })

      assert html =~ ~s(id="project-7-label")
      assert html =~ ~s(aria-labelledby="project-7-label")
      assert html =~ "Marketing site"
    end

    @tag subject: "LagrangeWeb.Shell.UI.SideNav/renders-empty-slot-beside-entry"
    test "renders the empty slot beside an entry list that has nothing in it" do
      html =
        render_component(&SideNav.side_nav_group/1, %{
          id: "project-7",
          label: "Marketing site",
          inner_block: slot(""),
          empty: slot("No sessions yet")
        })

      assert html =~ "No sessions yet"
    end
  end

  describe "side_nav_item/1" do
    @tag subject: "LagrangeWeb.Shell.UI.SideNav/current-entry-says-attribute-assistive"
    test "the current entry says so, in the attribute assistive tech reads" do
      html =
        render_component(&SideNav.side_nav_item/1, %{
          current?: true,
          inner_block: slot("Homepage copy")
        })

      assert html =~ ~s(aria-current="page")
      assert html =~ ~s(data-current="true")
    end

    @tag subject: "LagrangeWeb.Shell.UI.SideNav/entry-not-current-carries-no"
    test "an entry that is not current carries no aria-current at all" do
      html =
        render_component(&SideNav.side_nav_item/1, %{
          inner_block: slot("Pricing page")
        })

      refute html =~ "aria-current"
      assert html =~ ~s(data-current="false")
    end

    @tag subject: "LagrangeWeb.Shell.UI.SideNav/non-submitting-button-unless-caller"
    test "is a non-submitting button unless the caller asks for something else" do
      html = render_component(&SideNav.side_nav_item/1, %{inner_block: slot("Homepage copy")})

      assert html =~ ~s(<button)
      assert html =~ ~s(type="button")

      as_link =
        render_component(&SideNav.side_nav_item/1, %{
          as: "a",
          href: "/projects/7",
          inner_block: slot("Homepage copy")
        })

      assert as_link =~ ~s(<a)
      refute as_link =~ ~s(type=)
    end

    @tag subject: "LagrangeWeb.Shell.UI.SideNav/trailing-slot-renders-beside-label"
    test "the trailing slot renders beside the label rather than inside it" do
      html =
        render_component(&SideNav.side_nav_item/1, %{
          inner_block: slot("Homepage copy"),
          trailing: slot("running")
        })

      assert html =~ "Homepage copy"
      assert html =~ "running"
    end
  end

  describe "a whole list" do
    @tag subject: "LagrangeWeb.Shell.UI.SideNav/nests-entries-under-their-group"
    test "nests entries under their group and marks exactly one current" do
      assigns = %{}

      html =
        rendered_to_string(~H"""
        <SideNav.side_nav label="Sessions">
          <SideNav.side_nav_group id="project-1" label="Marketing site">
            <SideNav.side_nav_item current?={true}>Homepage copy</SideNav.side_nav_item>
            <SideNav.side_nav_item>Pricing page</SideNav.side_nav_item>
          </SideNav.side_nav_group>
          <SideNav.side_nav_group id="project-2" label="Internal tools">
            <SideNav.side_nav_item>Admin console</SideNav.side_nav_item>
          </SideNav.side_nav_group>
        </SideNav.side_nav>
        """)

      document = LazyHTML.from_fragment(html)

      assert 1 == Enum.count(LazyHTML.query(document, "nav[aria-label='Sessions']"))
      assert 2 == Enum.count(LazyHTML.query(document, "[data-part='side-nav-group']"))

      assert 2 ==
               Enum.count(
                 LazyHTML.query(
                   document,
                   "#project-1 ul[aria-labelledby='project-1-label'] [data-part='side-nav-item']"
                 )
               )

      current = LazyHTML.query(document, "[aria-current='page']")

      assert 1 == Enum.count(current)
      assert LazyHTML.text(current) =~ "Homepage copy"
    end
  end

  defp slot(text), do: [%{__slot__: :inner_block, inner_block: fn _, _ -> text end}]
end
