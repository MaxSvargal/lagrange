defmodule LagrangeGen.FormsTest do
  @moduledoc "Every generated form takes its classes from one module (`platform/FR-243`)."
  use ExUnit.Case, async: true

  import Igniter.Test

  alias LagrangeGen.Plan

  @parts ~w(form label input select textarea checkbox button errors)a
  @inputs ~w(title notes stage done count project_id attachment)

  defp plan do
    operations =
      for {page, suffix} <- [{"/", "live"}, {"/plain", "plain"}],
          {kind, slug, inputs} <- [
            {"create", "add", @inputs},
            {"update", "edit", @inputs},
            {"update", "mark", ["done"]},
            {"delete", "remove", []}
          ],
          do: %{
            "slug" => "#{slug}_#{suffix}",
            "entity" => "Task",
            "kind" => kind,
            "inputs" => inputs,
            "page" => page
          }

    Plan.new(%{
      "render" => "live",
      "pages" => [%{"path" => "/"}, %{"path" => "/plain", "render" => "plain"}],
      "entities" => [
        %{"name" => "Project", "fields" => [%{"name" => "name", "type" => "string"}]},
        %{
          "name" => "Task",
          "fields" => [
            %{"name" => "title", "type" => "string"},
            %{"name" => "notes", "type" => "text"},
            %{"name" => "stage", "type" => "choice", "values" => ["open", "shut"]},
            %{"name" => "done", "type" => "boolean"},
            %{"name" => "count", "type" => "integer"},
            %{"name" => "attachment", "type" => "file"}
          ],
          "relations" => [%{"kind" => "belongs_to", "name" => "project", "target" => "Project"}]
        }
      ],
      "operations" => operations
    })
  end

  defp compiled(files) do
    Code.compile_string("""
    defmodule FormProbeWeb.FormStyle do
      def class(part), do: "c-\#{part}"
    end
    """)

    for {"lib/form_probe_web/forms/" <> name, source} <- files do
      {[{module, _binary}], _warnings} =
        ExUnit.CaptureIO.with_io(:stderr, fn -> Code.compile_string(source) end)

      {Path.rootname(name), module}
    end
  end

  defp rendered(slug, module, pinned) do
    record = %{
      id: "r1",
      title: "t",
      notes: "n",
      stage: "open",
      done: true,
      count: 1,
      project_id: "p1"
    }

    assigns = %{
      values: %{},
      errors: %{String.to_atom(slug) => ["refused"]},
      page: "/",
      links: %{"project_id" => [%{id: "p1", name: "P"}]},
      pinned: pinned,
      records: [record],
      uploads: %{}
    }

    assigns |> module.form() |> Phoenix.HTML.Safe.to_iodata() |> IO.iodata_to_binary()
  end

  defp part("form", _attrs), do: :form
  defp part("label", _attrs), do: :label
  defp part("select", _attrs), do: :select
  defp part("textarea", _attrs), do: :textarea
  defp part("button", _attrs), do: :button

  defp part("input", attrs) do
    cond do
      attrs =~ ~s(type="hidden") -> :hidden
      attrs =~ ~s(type="checkbox") -> :checkbox
      true -> :input
    end
  end

  defp part("div", attrs), do: if(attrs =~ ~s(data-generated="errors"), do: :errors)
  defp part(_tag, _attrs), do: nil

  defp elements(html) do
    for [_tag, name, attrs] <- Regex.scan(~r/<(\w+)([^>]*)>/, html) do
      class =
        case Regex.run(~r/\sclass="([^"]*)"/, attrs) do
          [_attr, class] -> class
          nil -> nil
        end

      {part(name, attrs), class}
    end
  end

  @tag scenario: "platform/FR-243/S1"
  test "a class set once reaches every visible part of every form, and no hidden input" do
    elements =
      for {slug, module} <- compiled(Plan.render(plan(), app: "form_probe")),
          pinned <- [%{}, %{"project_id" => "p1"}],
          element <- elements(rendered(slug, module, pinned)),
          do: {slug, element}

    wrong =
      for {slug, {part, class}} <- elements,
          class != if(part in @parts, do: "c-#{part}"),
          do: {slug, part, class}

    assert wrong == []
    seen = MapSet.new(elements, fn {_slug, {part, _class}} -> part end)
    assert MapSet.subset?(MapSet.new([:hidden | @parts]), seen)
  end

  defp live_project(files) do
    test_project(
      files:
        Map.merge(files, %{
          "lib/test_web/router.ex" => """
          defmodule TestWeb.Router do
            use Phoenix.Router

            scope "/", TestWeb do
              live "/", HomeLive
            end
          end
          """,
          "lib/test_web/live.ex" =>
            ~s(defmodule TestWeb.Live do\n  @paths %{"home" => "/"}\nend\n),
          "lib/test_web/controllers/page_html/home.html.heex" => "<main>\n</main>\n"
        })
    )
  end

  defp content(igniter, path) do
    igniter = Igniter.include_existing_file(igniter, path)
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  @tag scenario: "platform/FR-243/S2"
  test "the build writes the style module once, and a later operation keeps the edited one" do
    built =
      Plan.new(%{
        "render" => "live",
        "entities" => [
          %{"name" => "Note", "fields" => [%{"name" => "title", "type" => "string"}]}
        ],
        "operations" => [
          %{"slug" => "add_note", "entity" => "Note", "kind" => "create", "inputs" => ["title"]}
        ]
      })
      |> Plan.render(app: "test")

    style = "lib/test_web/form_style.ex"
    assert built[style] == LagrangeGen.Forms.style(TestWeb)

    edited =
      String.replace(
        built[style],
        ~s{def class(:input), do: ""},
        ~s{def class(:input), do: "edited"}
      )

    igniter =
      built
      |> Map.put(style, edited)
      |> live_project()
      |> Igniter.compose_task("lagrange_gen.gen.operation", [
        "rename_note",
        "--entity",
        "Note",
        "--kind",
        "update",
        "--inputs",
        "title",
        "--page",
        "/"
      ])

    assert content(igniter, style) == edited

    for form <- ~w(add_note rename_note) do
      form = content(igniter, "lib/test_web/forms/#{form}.ex")
      assert form =~ "alias TestWeb.FormStyle"
      assert form =~ ~s|class={FormStyle.class(:input)}|
    end
  end
end
