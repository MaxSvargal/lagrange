defmodule AxonnKit.MountsTest do
  use ExUnit.Case, async: true

  alias AxonnKit.Mounts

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

    {additions, unmounted} =
      Mounts.additions(sources, "app", [operation("create_task", :create), operation("update_task", :update)])

    assert unmounted == []
    assert Map.keys(additions) == [@home]
    assert additions[@home] =~ "<AppWeb.Forms.UpdateTask.form"
    assert additions[@home] =~ "records={@tasks}"
    refute additions[@home] =~ "CreateTask"
  end

  test "a form the design binds by phx-submit or action is not mounted again (design/FR-360/S2)" do
    for page <- [@bound_live, @bound_site] do
      assert Mounts.additions(%{@home => page}, "app", [operation("create_task", :create)]) == {%{}, []}
    end
  end

  test "a form component already called, or a slug only named in prose, decide differently" do
    called = %{@home => "<AppWeb.Forms.UpdateTask.form values={@values} />"}
    assert Mounts.additions(called, "app", [operation("update_task", :update)]) == {%{}, []}

    prose = %{@home => "<p>Use update_task to rename it.</p>"}
    assert {%{@home => _}, []} = Mounts.additions(prose, "app", [operation("update_task", :update)])
  end

  test "the form's own module does not count as its mount" do
    sources = %{
      @home => "<main></main>",
      "lib/app_web/forms/update_task.ex" => ~s(<form phx-submit="update_task">)
    }

    assert {%{@home => _}, []} = Mounts.additions(sources, "app", [operation("update_task", :update)])
  end

  test "a create on a page that lists none of its rows lists them; one that does, does not" do
    {additions, []} = Mounts.additions(%{@home => "<main></main>"}, "app", [operation("create_task", :create)])
    assert additions[@home] =~ "records={@tasks}"

    listed = %{@home => ~s(<li :for={task <- @tasks}>{task.title}</li>)}
    {additions, []} = Mounts.additions(listed, "app", [operation("create_task", :create)])
    refute additions[@home] =~ "records="
  end

  test "applying the additions and asking again adds nothing (design/FR-360/S3)" do
    sources = %{@home => @bound_live}
    operations = [operation("update_task", :update), operation("delete_task", :delete)]

    {additions, []} = Mounts.additions(sources, "app", operations)
    applied = Map.merge(sources, additions, fn _path, source, addition -> source <> addition end)

    assert Mounts.additions(applied, "app", operations) == {%{}, []}
  end

  test "an operation whose page has no template is answered, not raised" do
    about = operation("update_task", :update, "/about")

    assert Mounts.additions(%{@home => "<main></main>"}, "app", [about]) == {%{}, [about]}
  end
end
