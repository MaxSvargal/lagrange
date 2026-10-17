defmodule AxonnGen.ViewTest do
  @moduledoc """
  The test an entity's views are generated with (`design/FR-364`): its
  first view with a field, given in the address, lists only its rows and
  marks its control current; an address naming no view lists them all.
  Written for an entity a visitor reads, with a text field to tell rows
  apart and no link a row needs.
  """

  alias AxonnGen.Plan

  @doc "Where `table`'s view test goes."
  def path(app, table), do: "test/#{app}_web/views/#{table}_test.exs"

  @doc "The test of `entity`'s views, or `nil` for an entity it cannot seed and read as a visitor."
  def source(names, app, entity) do
    with true <- Plan.scope(entity) in ~w(visitor public),
         [] <- for(%{"kind" => "belongs_to"} = link <- entity["relations"] || [], do: link),
         %{} = view <- Enum.find(Plan.views(entity), & &1["field"]),
         {:ok, hidden} <- other(entity, view),
         %{"name" => marker} <-
           Enum.find(entity["fields"] || [], &(&1["type"] in ["string", "text"])) do
      render(names, app, entity, view, hidden, marker)
    else
      _untestable -> nil
    end
  end

  defp other(_entity, %{"value" => value}) when is_boolean(value), do: {:ok, not value}

  defp other(entity, %{"field" => field, "value" => value}) do
    case Enum.find(entity["fields"], &(&1["name"] == field))["values"] do
      [_ | _] = values -> with [other | _] <- values -- [value], do: {:ok, other}
      _free -> {:ok, value <> "-other"}
    end
  end

  defp render(names, app, entity, view, hidden, marker) do
    atoms? =
      Enum.any?(
        entity["fields"],
        &(&1["name"] == view["field"] and &1["values"] not in [nil, []])
      )

    literal = fn value ->
      if atoms? and is_binary(value), do: inspect(String.to_atom(value)), else: inspect(value)
    end

    ~S'''
    defmodule __WEB__.Views.__CAMEL__Test do
      use ExUnit.Case, async: false

      import Phoenix.ConnTest

      @endpoint __WEB__.Endpoint
      @resource __RESOURCE__
      @visitor "view-test-visitor"

      setup do
        owner = Ecto.Adapters.SQL.Sandbox.start_owner!(__REPO__, shared: true)
        on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)

        mark = Integer.to_string(System.unique_integer([:positive]))
        seed!(%{__FIELD__: __SHOWN__, __MARKER__: "shown-" <> mark})
        seed!(%{__FIELD__: __HIDDEN__, __MARKER__: "hidden-" <> mark})
        %{mark: mark}
      end

      test "chosen in the address and reloaded, __NAME__ lists only its rows and is current", %{mark: mark} do
        {path, html} = listing(mark, "?view=__SLUG__")

        refute html =~ "hidden-" <> mark, "#{path}?view=__SLUG__ lists rows __NAME__ leaves out"

        for [_control, attrs] <- Regex.scan(~r{<(?:button|a)\b([^>]*)>\s*__ESCAPED__\s*</(?:button|a)>}i, html) do
          assert attrs =~ ~r/aria-(?:selected|pressed|current)="true"/, "the __NAME__ control is not marked current"
        end
      end

      test "an address naming a view the page does not have lists every row", %{mark: mark} do
        {_path, html} = listing(mark, "?view=no-such-view")

        assert html =~ "hidden-" <> mark
      end

      defp seed!(attrs) do
        owner = if Ash.Resource.Info.attribute(@resource, :visitor_id), do: %{visitor_id: @visitor}, else: %{}
        __WEB__.Samples.seed!(@resource, Map.merge(owner, attrs))
      end

      defp listing(mark, query) do
        pages =
          for %{verb: :get, path: path} <- Phoenix.Router.routes(__WEB__.Router),
              not String.contains?(path, [":", "*"]),
              do: path

        Enum.find_value(pages, fn path ->
          html = listed(path <> query)
          if html =~ "shown-" <> mark, do: {path, html}
        end) || flunk("no page of #{inspect(pages)} lists the __TABLE__ rows")
      end

      defp listed(path) do
        build_conn()
        |> Plug.Test.init_test_session(%{visitor_id: @visitor})
        |> get(path)
        |> then(&if(&1.status == 200, do: &1.resp_body, else: ""))
      end
    end
    '''
    |> String.replace("__WEB__", inspect(names.web))
    |> String.replace(
      "__CAMEL__",
      Macro.camelize(entity["table"] || AxonnApp.Naming.table(entity["name"]))
    )
    |> String.replace("__RESOURCE__", AxonnApp.Naming.module(app, entity["name"]))
    |> String.replace("__REPO__", inspect(names.repo))
    |> String.replace("__FIELD__", view["field"])
    |> String.replace("__SHOWN__", literal.(view["value"]))
    |> String.replace("__HIDDEN__", literal.(hidden))
    |> String.replace("__MARKER__", marker)
    |> String.replace("__TABLE__", entity["table"] || AxonnApp.Naming.table(entity["name"]))
    |> String.replace("__SLUG__", view["slug"])
    |> String.replace("__ESCAPED__", view["name"] |> Regex.escape() |> String.replace("/", "\\/"))
    |> String.replace("__NAME__", view["name"])
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end
end
