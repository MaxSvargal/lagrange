defmodule LagrangeGen.MountsTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.Mounts

  @home "lib/app_web/controllers/page_html/home.html.heex"

  @bound_live """
  <main>
    <form phx-submit="create_task"><input name="title" /></form>
  </main>
  """

  @bound_site """
  <main>
    <form method="post" action="/actions/create_task"><input name="title" /></form>
  </main>
  """

  defp operation(slug, kind, page \\ "/"),
    do: %{slug: slug, kind: kind, entity: "Task", table: "tasks", page: page}

  test "an update the design does not show is mounted on its page with the rows (design/FR-360/S1)" do
    sources = %{@home => @bound_live}

    {placed, unmounted} =
      Mounts.placed(sources, "app", [
        operation("create_task", :create),
        operation("update_task", :update)
      ])

    assert unmounted == []
    assert Map.keys(placed) == [@home]
    assert placed[@home] =~ "<AppWeb.Forms.UpdateTask.form"
    assert placed[@home] =~ "records={@tasks}"
    refute placed[@home] =~ "CreateTask"
  end

  test "a form the design binds by phx-submit or action is not mounted again (design/FR-360/S2)" do
    for page <- [@bound_live, @bound_site] do
      assert Mounts.placed(%{@home => page}, "app", [operation("create_task", :create)]) ==
               {%{}, []}
    end
  end

  describe "design/FR-361: a row's own delete and toggle" do
    @fields %{"title" => %{"type" => "string"}, "done" => %{"type" => "boolean"}}

    defp update(inputs),
      do: Map.merge(operation("update_task", :update), %{inputs: inputs, fields: @fields})

    @clicked ~s(<li :for={task <- @tasks}><input type="checkbox" phx-click="update_task" data-generated="toggle" /><button phx-click="delete_task">x</button></li>)
    @posted ~s(<li :for={task <- @tasks}><form method="post" action="/actions/update_task" data-generated="toggle"><input type="checkbox" /></form></li>)

    test "a click on a live row mounts its delete and its toggle" do
      assert Mounts.placed(%{@home => @clicked}, "app", [
               operation("delete_task", :delete),
               update(["done"])
             ]) == {%{}, []}
    end

    test "a plain row's toggle form mounts the toggle" do
      assert Mounts.placed(%{@home => @posted}, "app", [update(["done"])]) == {%{}, []}
    end

    test "a toggle does not stand in for an update with other inputs" do
      for page <- [@clicked, @posted] do
        assert {%{@home => added}, []} =
                 Mounts.placed(%{@home => page}, "app", [update(["title", "done"])])

        assert added =~ "AppWeb.Forms.UpdateTask.form"
      end
    end
  end

  test "a form component already called, or a slug only named in prose, decide differently" do
    called = %{@home => "<AppWeb.Forms.UpdateTask.form values={@values} />"}
    assert Mounts.placed(called, "app", [operation("update_task", :update)]) == {%{}, []}

    prose = %{@home => "<p>Use update_task to rename it.</p>"}
    assert {%{@home => _}, []} = Mounts.placed(prose, "app", [operation("update_task", :update)])
  end

  test "the form's own module does not count as its mount" do
    sources = %{
      @home => "<main></main>",
      "lib/app_web/forms/update_task.ex" => ~s(<form phx-submit="update_task">)
    }

    assert {%{@home => _}, []} =
             Mounts.placed(sources, "app", [operation("update_task", :update)])
  end

  test "a create on a page that lists none of its rows lists them; one that does, does not" do
    {placed, []} =
      Mounts.placed(%{@home => "<main></main>"}, "app", [operation("create_task", :create)])

    assert placed[@home] =~ "records={@tasks}"

    listed = %{@home => ~s(<li :for={task <- @tasks}>{task.title}</li>)}
    {placed, []} = Mounts.placed(listed, "app", [operation("create_task", :create)])
    refute placed[@home] =~ "records="
  end

  test "applying the placed forms and asking again adds nothing (design/FR-360/S3)" do
    sources = %{@home => @bound_live}
    operations = [operation("update_task", :update), operation("delete_task", :delete)]

    {placed, []} = Mounts.placed(sources, "app", operations)
    applied = Map.merge(sources, placed)

    assert Mounts.placed(applied, "app", operations) == {%{}, []}
  end

  describe "design/FR-362: a mounted form goes where its entity's rows are" do
    @listed ~S"""
    <main>
      <h1>Tasks</h1>
      <ul id="list">
        <li :for={task <- @tasks} id={"task-#{task.id}"}>
          <span>{task.title}</span>
          <input type="checkbox" />
        </li>
      </ul>
      <footer>Made by hand</footer>
    </main>
    """

    defp row(source) do
      [_before, row] = String.split(source, ":for={task <- @tasks}", parts: 2)
      [row | _after] = String.split(row, "</li>", parts: 2)
      row
    end

    defp placed(page, operation) do
      {%{@home => placed}, []} = Mounts.placed(%{@home => page}, "app", [operation])
      placed
    end

    test "an update sits inside each task's row (S1)" do
      page = placed(@listed, operation("update_task", :update))

      assert row(page) =~ "<AppWeb.Forms.UpdateTask.form"
      assert row(page) =~ "records={[task]}"
      assert page |> String.split("UpdateTask.form") |> length() == 2
      assert page =~ ~r{</ul>\s*<footer>}
    end

    test "a delete sits inside each task's row" do
      assert row(placed(@listed, operation("delete_task", :delete))) =~
               "<AppWeb.Forms.DeleteTask.form"
    end

    test "a create goes directly before the list" do
      page = placed(@listed, operation("create_task", :create))

      assert page =~ ~r{<AppWeb\.Forms\.CreateTask\.form[^>]*/>\s*<ul id="list">}
      refute row(page) =~ "CreateTask"
    end

    test "a page with no list keeps the append (S2)" do
      page = placed("<main>\n  <h1>Tasks</h1>\n</main>\n", operation("update_task", :update))

      assert page =~
               ~r{</main>\s*<AppWeb\.Forms\.UpdateTask\.form[^>]*records=\{@tasks\}[^>]*/>\s*\z}
    end

    test "a list of another table does not take the form" do
      page =
        placed(
          ~s(<ul><li :for={note <- @notes}>{note.body}</li></ul>),
          operation("update_task", :update)
        )

      assert page =~ ~r{</ul>\s*<AppWeb\.Forms\.UpdateTask\.form}
    end

    test "an attribute holding > does not end the tag" do
      page =
        placed(
          ~s(<ul><li :for={task <- @tasks} class={if task.rank > 1, do: "late"}>{task.title}</li></ul>),
          operation("update_task", :update)
        )

      assert row(page) =~ "UpdateTask.form"
    end
  end

  test "an operation whose page has no template is answered, not raised" do
    about = operation("update_task", :update, "/about")

    assert Mounts.placed(%{@home => "<main></main>"}, "app", [about]) == {%{}, [about]}
  end
end
