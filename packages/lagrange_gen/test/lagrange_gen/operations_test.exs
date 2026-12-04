defmodule LagrangeGen.OperationsTest.Content do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(LagrangeGen.OperationsTest.Content.Note)
  end
end

defmodule LagrangeGen.OperationsTest.Content.Note do
  use Ash.Resource,
    domain: LagrangeGen.OperationsTest.Content,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:visitor_id, :string, public?: true)
    attribute(:title, :string, public?: true)
    attribute(:body, :string, public?: true)
    attribute(:extra, :string, public?: true)
    attribute(:attachment, :string, public?: true)
  end

  actions do
    defaults([:read])

    create :create do
      accept([:title, :body, :extra, :attachment])
    end
  end
end

defmodule LagrangeGen.OperationsTest do
  use ExUnit.Case, async: true

  @moduletag :capture_log

  alias LagrangeGen.OperationsTest.Content.Note
  alias LagrangeGen.Plan

  @fields for name <- ~w(title body extra), do: %{"name" => name, "type" => "string"}

  defp files(fields \\ @fields, inputs \\ ["title", "body"]) do
    %{
      "render" => "live",
      "entities" => [%{"name" => "Note", "fields" => fields}],
      "operations" => [
        %{"slug" => "create_note", "entity" => "Note", "kind" => "create", "inputs" => inputs}
      ]
    }
    |> Plan.new()
    |> Plan.render(app: "inputs_once")
  end

  defp compiled(dispatcher, name) do
    [{operations, _binary} | _] =
      dispatcher
      |> String.replace("InputsOnce.Content.Note", inspect(Note))
      |> String.replace("InputsOnceWeb.Operations", "InputsOnceWeb.#{name}")
      |> Code.compile_string()

    operations
  end

  @tag scenario: "platform/FR-244/S1"
  test "the dispatcher names the inputs once and the create clause reads them through inputs/1" do
    dispatcher = files()["lib/inputs_once_web/operations.ex"]

    assert length(String.split(dispatcher, ~s(["title", "body"]))) - 1 == 1
    assert dispatcher =~ ~s(inputs: ["title", "body"], files: [])

    assert dispatcher =~
             ~r/def run\(:create_note,.*input\(params, [\w.]+, inputs\(:create_note\), :create/s

    assert dispatcher =~ "defp inputs(slug)"
  end

  @tag scenario: "platform/FR-244/S1"
  test "an upload operation's file is read through inputs/1 with its inputs" do
    fields = [
      %{"name" => "title", "type" => "string"},
      %{"name" => "attachment", "type" => "file"}
    ]

    dispatcher = files(fields, ["title", "attachment"])["lib/inputs_once_web/operations.ex"]

    assert dispatcher =~ ~s(inputs: ["title"], files: ["attachment"])

    params = %{"title" => "with a file", "attachment" => "the file"}
    assert compiled(dispatcher, Upload).submit(:create_note, params, Ecto.UUID.generate()) == :ok
    assert [%{title: "with a file", attachment: "the file"}] = Ash.read!(Note)
  end

  @tag scenario: "platform/FR-244/S2"
  test "an input added to the entry and the form alone is saved, and the test names no inputs" do
    files = files()

    dispatcher =
      files["lib/inputs_once_web/operations.ex"]
      |> String.replace(~s(inputs: ["title", "body"]), ~s(inputs: ["title", "body", "extra"]))

    form =
      String.replace(
        files["lib/inputs_once_web/forms/create_note.ex"],
        ~r/(\n\s*<button )/,
        ~s(\n        <input type="text" name="extra" />\\1),
        global: false
      )

    params =
      for [_, name] <- Regex.scan(~r/name="(\w+)"/, form),
          name not in ~w(_page _csrf_token),
          into: %{},
          do: {name, name <> " value"}

    assert Map.keys(params) |> Enum.sort() == ~w(body extra title)

    assert compiled(dispatcher, Added).submit(:create_note, params, Ecto.UUID.generate()) == :ok

    assert [%{title: "title value", body: "body value", extra: "extra value"}] =
             Ash.read!(Note)

    test = files["test/inputs_once_web/operations/create_note_test.exs"]
    assert test =~ "@inputs Enum.find(InputsOnceWeb.Operations.operations()"
    refute test =~ ~s("title")
  end
end
