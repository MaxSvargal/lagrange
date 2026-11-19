defmodule LagrangeGen.BindOperationTest do
  @moduledoc "`lagrange_gen.bind.operation` binds a drawn form to an operation on request (`platform/FR-311`)."
  use ExUnit.Case, async: true

  import Igniter.Test

  alias LagrangeGen.Bind

  @template "lib/test_web/components/design/home/main.html.heex"
  @operations "lib/test_web/operations.ex"

  @head ~S"""
  <main class="todo">
    <nav class="tabs"><a href="/" class="tab tab-active">All</a><a href="/done" class="tab">Done</a></nav>
    <h1 class="text-xl">Things to do</h1>
  """

  @form ~S(<form class="add-task" action="#">)
  @inputs ~S"""

      <label for="new-title" class="label">Title</label>
      <input id="new-title" name="new-title" class="input input-bordered" placeholder="Buy milk" />
      <label>Colour <input type="color" name="colour" /></label>
      <button class="btn">Add</button>
  """

  @tail ~S"""
    </form>
    <ul><li :for={task <- @tasks}>{task.title}</li></ul>
    <p class="muted">Nothing else to do today.</p>
  </main>
  """

  @drawn @head <> "  " <> @form <> @inputs <> @tail

  defp project(template, operations) do
    test_project(
      files: %{
        @template => template,
        @operations =>
          "defmodule TestWeb.Operations do\n  @operations [\n    " <>
            Enum.join(operations, ",\n    ") <> "\n  ]\nend\n"
      }
    )
  end

  @create ~s(%{slug: :create_task, entity: Test.Content.Task, kind: :create, inputs: ["title"]})

  defp bound(igniter) do
    {:ok, source} = Rewrite.source(igniter.rewrite, @template)
    Rewrite.Source.get(source, :content)
  end

  @tag scenario: "platform/FR-311/S1"
  test "a drawn task form submits the operation, its input named after the field, with its test" do
    igniter =
      project(@drawn, [@create])
      |> Igniter.compose_task("lagrange_gen.bind.operation", [
        "create_task",
        "--template",
        @template
      ])

    page = bound(igniter)
    [form] = Bind.forms(page)

    assert form.text =~ ~s(phx-submit="create_task") or
             form.text =~ ~s(action="/actions/create_task")

    refute form.text =~ ~s(action="#")
    titled = Enum.find(form.controls, &(&1.label == "Title"))
    assert LagrangeApp.Probe.Form.field(titled.name) == "title"
    assert page =~ ~s(data-generated="errors")
    assert_has_notice(igniter, &(&1 =~ "submitted #" and &1 =~ "now submits create_task"))

    assert_creates(igniter, "test/test_web/operations/create_task_test.exs")
    test = created(igniter, "test/test_web/operations/create_task_test.exs")
    assert test =~ "LagrangeApp.Probe.findings(:create_task)"
  end

  @tag scenario: "platform/FR-311/S2"
  test "nothing outside the opening tag, the input names and the added inputs changes" do
    for {before, form, inputs, rest} <- variants(),
        base <- [:app, :site] do
      template = before <> form <> inputs <> rest

      {:ok, page, _notices} =
        Bind.operation(
          template,
          %{slug: "create_task", kind: :create, inputs: ["title"]},
          base,
          nil
        )

      assert String.starts_with?(page, before)
      assert String.ends_with?(page, rest)
      [bound] = Bind.forms(page)
      assert strip(page, bound) == strip(template, hd(Bind.forms(template)))
    end
  end

  @tag scenario: "platform/FR-311/S3"
  test "an input no field matches stays and is reported with its line" do
    igniter =
      project(@drawn, [@create])
      |> Igniter.compose_task("lagrange_gen.bind.operation", [
        "create_task",
        "--template",
        @template
      ])

    assert bound(igniter) =~ ~s(<input type="color" name="colour" />)

    assert_has_notice(
      igniter,
      &(&1 =~ "line 7" and &1 =~ "colour (Colour)" and &1 =~ "left as drawn")
    )
  end

  test "an update binds by label and carries the row's id from the enclosing row" do
    drawn = ~S"""
    <ul>
      <li :for={task <- @tasks} class="row">
        <form class="rename">
          <input aria-label="Title" value={task.title} />
        </form>
      </li>
    </ul>
    """

    {:ok, page, []} =
      Bind.operation(
        drawn,
        %{slug: "rename_task", kind: :update, inputs: ["title"], entity: "Task"},
        :site,
        nil
      )

    assert page =~ ~s(<input name="title" aria-label="Title" value={task.title} />)
    assert page =~ ~s(<input type="hidden" name="id" value={task.id} />)
    assert page =~ ~s(name="_csrf_token")
    assert page =~ ~s(<form method="post" action="/actions/rename_task" class="rename">)
  end

  test "a template with several forms and no --form binds nothing and lists them" do
    drawn = "<form id=\"a\"></form>\n<form id=\"b\"></form>\n"

    assert {:error, listing} =
             Bind.operation(drawn, %{slug: "x", kind: :create, inputs: []}, :app, nil)

    assert listing =~ "1: line 1" and listing =~ "2: line 2"

    igniter =
      project(drawn, [~s(%{slug: :x, entity: Test.Content.Task, kind: :create, inputs: []})])
      |> Igniter.compose_task("lagrange_gen.bind.operation", ["x", "--template", @template])

    assert_has_issue(igniter, &(&1 =~ "pass --form N"))
    assert bound(igniter) == drawn
  end

  defp created(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  defp variants do
    for before <- [@head, "", "<section class=\"card\">\n  <!-- <form> in a comment -->\n"],
        form <- [@form, ~s(<form>), ~s(<form id="t" phx-submit="old" class={@c}>)],
        inputs <- [@inputs, ~s(<input type="text" name="task[title]" class="w-full" />)],
        rest <- [@tail, "</form>\n"],
        do: {before, form, inputs, rest}
  end

  # The template with the form's opening tag, the error place before it, the
  # inputs it added and every input's name taken out: what the bind must keep.
  defp strip(page, form) do
    page
    |> binary_part(0, form.at)
    |> String.replace(~r/<div data-generated="errors".*<\/div>\n\s*\z/s, "")
    |> Kernel.<>(
      page
      |> binary_part(
        form.at + byte_size(form.text),
        byte_size(page) - form.at - byte_size(form.text)
      )
      |> String.replace(
        ~r/\A(\n\s*<input type="hidden" name="(_csrf_token|_page|id)"[^\n]*?\/>)+/,
        ""
      )
      |> String.replace(~r/\sname="[^"]*"/, "")
    )
  end
end
