defmodule AxonnKit.Forms do
  @moduledoc """
  The form component an operation is submitted from. A refusal shows above
  the form in `[data-generated="errors"]`, with the visitor's values kept.
  An update or a delete renders one form per row the visitor can see,
  carrying the row's id. A create on a page that lists none of its rows
  lists them under the form, so what was saved is seen.
  """

  def call(web, operation, listed? \\ true)

  def call(web, %{kind: :create} = operation, true) do
    ~s(<#{inspect(module(web, operation))}.form values={@values} errors={@errors} page={@page} />)
  end

  def call(web, %{kind: :create} = operation, false) do
    ~s(<#{inspect(module(web, operation))}.form values={@values} errors={@errors} page={@page} records={@#{operation.table}} />)
  end

  def call(web, operation, _listed?) do
    ~s(<#{inspect(module(web, operation))}.form values={@values} errors={@errors} page={@page} records={@#{operation.table}} />)
  end

  def component(web, base, operation) do
    ~S'''
    defmodule __MODULE__ do
      use Phoenix.Component

      attr :values, :map, default: %{}
      attr :errors, :map, default: %{}
      attr :page, :string, required: true
    __RECORDS_ATTR__
      def form(assigns) do
        ~H"""
        <section data-operation="__SLUG__">
          <div data-generated="errors" :if={@errors[:__SLUG__] not in [nil, []]}>
            <p :for={message <- @errors[:__SLUG__]}>{message}</p>
          </div>
    __FORM__
        </section>
        """
      end
    __HELPERS__end
    '''
    |> String.replace("__MODULE__", inspect(module(web, operation)))
    |> String.replace("__RECORDS_ATTR__", records_attr(operation))
    |> String.replace("__FORM__", form(base, operation))
    |> String.replace("__HELPERS__", helpers(operation))
    |> String.replace("__SLUG__", operation.slug)
  end

  def module(web, operation), do: Module.concat([web, Forms, AxonnKit.camelize(operation.slug)])

  defp records_attr(%{kind: :create}), do: "  attr :records, :list, default: nil\n"
  defp records_attr(_operation), do: "  attr :records, :list, default: []\n"

  defp form(base, %{kind: :create} = operation) do
    inputs =
      Enum.map_join(operation.inputs, "", fn input ->
        ~s'''
                <label for="__SLUG__-#{input}">#{AxonnKit.humanize(input)}</label>
                <input id="__SLUG__-#{input}" name="#{input}" value={(@values[:__SLUG__] || %{})["#{input}"]} />
        '''
      end)

    fields = Enum.map_join(operation.inputs, " ", &"{record.#{&1}}")

    ~s'''
          <form id="__SLUG__" #{submit(base, operation)}>
    #{hidden(base)}#{inputs}        <button type="submit">#{AxonnKit.humanize(operation.slug)}</button>
          </form>
          <ul :if={@records} data-generated="rows">
            <li :for={record <- @records} id={"__SLUG__-\#{record.id}"}>#{fields}</li>
          </ul>
    '''
  end

  defp form(base, operation) do
    inputs =
      Enum.map_join(operation.inputs, "", fn input ->
        ~s'''
                <label for={"__SLUG__-\#{record.id}-#{input}"}>#{AxonnKit.humanize(input)}</label>
                <input id={"__SLUG__-\#{record.id}-#{input}"} name="#{input}" value={value(@values, record, "#{input}")} />
        '''
      end)

    ~s'''
          <form :for={record <- @records} id={"__SLUG__-\#{record.id}"} #{submit(base, operation)}>
    #{hidden(base)}        <input type="hidden" name="id" value={record.id} />
    #{inputs}        <button type="submit">#{AxonnKit.humanize(operation.slug)}</button>
          </form>
    '''
  end

  defp submit(:app, operation), do: ~s(phx-submit="#{operation.slug}")

  defp submit(:site, operation),
    do: ~s(method="post" action="#{AxonnKit.Naming.operation_path(operation.slug)}")

  defp hidden(:app), do: ""

  defp hidden(:site) do
    ~s'''
            <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
            <input type="hidden" name="_page" value={@page} />
    '''
  end

  defp helpers(%{kind: :update}) do
    ~S'''

      defp value(values, record, input) do
        case values[:__SLUG__] do
          %{^input => value} -> value
          _not_refused -> record |> Map.get(String.to_existing_atom(input)) |> to_string()
        end
      end
    '''
  end

  defp helpers(_operation), do: ""
end
