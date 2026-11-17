if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.OwnerList do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.gen.owner_list Order"
    @moduledoc """
    Lists a resource's rows on the owner area's index page at `/owner`
    (`platform/FR-273`): a table of its public attributes, newest first,
    and its test. The resource is a name in `<App>.Content` or a full
    module. Adds the owner area when there is none.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Lists a resource's rows, newest first, on the owner page at /owner"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :lagrange_gen,
        example: @example,
        positional: [:resource]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      name = igniter.args.positional.resource
      resource = resource(igniter, name)
      web_module = LagrangeGen.web(igniter)
      web = inspect(web_module)
      owner_html = Module.concat(web_module, OwnerHTML)
      short = resource |> Module.split() |> List.last()

      title =
        short |> LagrangeApp.Naming.table() |> String.replace("_", " ") |> String.capitalize()

      {owner_area?, igniter} = Igniter.Project.Module.module_exists(igniter, owner_html)

      igniter
      |> then(fn igniter ->
        if owner_area?,
          do: igniter,
          else: Igniter.compose_task(igniter, "lagrange_gen.gen.owner_area", [])
      end)
      |> LagrangeGen.create_module(Module.concat(web_module, OwnerLists), component(web))
      |> LagrangeGen.insert(
        LagrangeGen.module_path(igniter, owner_html),
        "resource={#{inspect(resource)}}",
        "</main>",
        "  <#{web}.OwnerLists.rows resource={#{inspect(resource)}} title=\"#{title}\" />\n    </main>"
      )
      |> LagrangeGen.create_module(
        Module.concat(web_module, :"Owner#{short}ListTest"),
        test(LagrangeGen.app(igniter), web, short, title),
        :test
      )
    end

    defp resource(igniter, name) do
      if String.contains?(name, "."),
        do: Module.concat([name]),
        else: LagrangeGen.resource(igniter, LagrangeGen.camelize(name))
    end

    defp component(web) do
      ~S'''
      defmodule WEB.OwnerLists do
        @moduledoc "A resource's rows as a table on the owner page, newest first."

        use WEB, :html

        @limit 100
        @newest [:inserted_at, :created_at, :updated_at]

        @doc "The newest rows of `resource`, one column per public attribute."
        attr :resource, :atom, required: true
        attr :title, :string, required: true

        def rows(assigns) do
          assigns =
            assign(assigns, columns: columns(assigns.resource), rows: newest(assigns.resource))

          ~H"""
          <section class="owner-list">
            <h2>{@title}</h2>
            <p :if={@rows == []}>None yet.</p>
            <table :if={@rows != []}>
              <thead>
                <tr><th :for={column <- @columns}>{Phoenix.Naming.humanize(column)}</th></tr>
              </thead>
              <tbody>
                <tr :for={row <- @rows}>
                  <td :for={column <- @columns}>{cell(Map.get(row, column))}</td>
                </tr>
              </tbody>
            </table>
          </section>
          """
        end

        defp columns(resource) do
          keys = Ash.Resource.Info.primary_key(resource)

          for attribute <- Ash.Resource.Info.public_attributes(resource),
              attribute.name not in keys and not attribute.sensitive?,
              do: attribute.name
        end

        defp newest(resource) do
          query = Ash.Query.limit(resource, @limit)

          query =
            case Enum.find(@newest, &Ash.Resource.Info.attribute(resource, &1)) do
              nil -> query
              field -> Ash.Query.sort(query, [{field, :desc}])
            end

          Ash.read!(query, authorize?: false)
        end

        defp cell(nil), do: ""
        defp cell(%DateTime{} = at), do: Calendar.strftime(at, "%Y-%m-%d %H:%M")
        defp cell(%NaiveDateTime{} = at), do: Calendar.strftime(at, "%Y-%m-%d %H:%M")
        defp cell(value) when is_binary(value), do: value
        defp cell(value) when is_atom(value) or is_number(value), do: to_string(value)
        defp cell(%Decimal{} = value), do: Decimal.to_string(value, :normal)
        defp cell(%Date{} = value), do: Date.to_iso8601(value)
        defp cell(value), do: inspect(value)
      end
      '''
      |> String.replace("WEB", web)
    end

    defp test(app, web, short, title) do
      """
      defmodule #{web}.Owner#{short}ListTest do
        use #{web}.ConnCase, async: true

        import PhoenixTest

        test "the owner page lists #{String.downcase(title)}", %{conn: conn} do
          conn
          |> as_owner(:#{app})
          |> visit("/owner")
          |> assert_has(".owner-list h2", text: "#{title}")
        end
      end
      """
    end
  end
end
