defmodule LagrangeGen.Forms do
  @moduledoc """
  The form component an operation is submitted from. A refusal shows above
  the form in `[data-generated="errors"]`, with the visitor's values kept.
  An update or a delete renders one form per row the visitor can see,
  carrying the row's id. A create on a page that lists none of its rows
  lists them under the form, so what was saved is seen, each linking to its
  record page when its entity has one.
  """
  @moduledoc tier: :public

  def call(web, operation, listed? \\ true)

  def call(web, %{kind: :create} = operation, true) do
    ~s(<#{inspect(module(web, operation))}.form values={@values} errors={@errors} page={@page}#{links(operation)}#{uploads(operation)}#{return_to()} />)
  end

  def call(web, %{kind: :create} = operation, false) do
    ~s(<#{inspect(module(web, operation))}.form values={@values} errors={@errors} page={@page} records={@#{operation.table}}#{links(operation)}#{uploads(operation)}#{return_to()} />)
  end

  def call(web, operation, {:pinned, pinned}) do
    values = Enum.map_join(pinned, ", ", fn {input, value} -> ~s("#{input}" => #{value}) end)
    unpinned = %{operation | inputs: operation.inputs -- Map.keys(pinned)}

    ~s(<#{inspect(module(web, operation))}.form values={@values} errors={@errors} page={@page} pinned={%{#{values}}}#{links(unpinned)}#{uploads(operation)}#{return_to()} />)
  end

  def call(web, operation, {:row, var}) do
    ~s(<#{inspect(module(web, operation))}.form values={@values} errors={@errors} page={@page} records={[#{var}]}#{links(operation)}#{uploads(operation)}#{return_to()} />)
  end

  def call(web, operation, _listed?) do
    ~s(<#{inspect(module(web, operation))}.form values={@values} errors={@errors} page={@page} records={@#{operation.table}}#{links(operation)}#{uploads(operation)}#{return_to()} />)
  end

  defp return_to, do: " return_to={assigns[:return_to]}"

  @doc "The `uploads` attribute a form sending files is given: the LiveView's, none on a plain page."
  def uploads(operation) do
    if Map.get(operation, :files, []) == [], do: "", else: " uploads={assigns[:uploads] || %{}}"
  end

  defp links(operation) do
    case for {input, %{table: table}} <- Map.get(operation, :links, %{}),
             input in operation.inputs,
             do: ~s("#{input}" => @#{table}) do
      [] -> ""
      pairs -> " links={%{#{Enum.join(pairs, ", ")}}}"
    end
  end

  def component(web, base, operation) do
    ~S'''
    defmodule __MODULE__ do
      use Phoenix.Component
      alias __WEB__.FormStyle

      attr :values, :map, default: %{}
      attr :errors, :map, default: %{}
      attr :page, :string, required: true
      attr :return_to, :string, default: nil
      attr :links, :map, default: %{}
      attr :pinned, :map, default: %{}
    __UPLOADS_ATTR____RECORDS_ATTR__
      def form(assigns) do
        ~H"""
        <section data-operation="__SLUG__">
          <div data-generated="errors" class={FormStyle.class(:errors)} :if={@errors[:__SLUG__] not in [nil, []]}>
            <p :for={message <- @errors[:__SLUG__]}>{message}</p>
          </div>
    __FORM__
        </section>
        """
      end
    __HELPERS__end
    '''
    |> String.replace("__MODULE__", inspect(module(web, operation)))
    |> String.replace("__WEB__", inspect(web))
    |> String.replace("__RECORDS_ATTR__", records_attr(operation))
    |> String.replace(
      "__UPLOADS_ATTR__",
      if(files(operation) == [], do: "", else: "  attr :uploads, :map, default: %{}\n")
    )
    |> String.replace("__FORM__", form(base, operation))
    |> String.replace("__HELPERS__", helpers(operation))
    |> String.replace("__SLUG__", operation.slug)
  end

  @doc "The style module every form of `web` reads its classes from (`platform/FR-243`), every class empty."
  def style(web),
    do:
      String.replace(
        LagrangeGen.Template.read(:lagrange_gen, "form_style.ex"),
        "MyAppWeb",
        inspect(web)
      )

  def style_module(web), do: Module.concat(web, FormStyle)

  def module(web, operation),
    do: Module.concat([web, Forms, LagrangeGen.camelize(operation.slug)])

  defp records_attr(%{kind: :create}), do: "  attr :records, :list, default: nil\n"
  defp records_attr(_operation), do: "  attr :records, :list, default: []\n"

  defp form(base, %{kind: :create} = operation) do
    inputs =
      Enum.map_join(operation.inputs, "", fn input ->
        control(
          operation,
          input,
          ~s("__SLUG__-#{input}"),
          ~s<(@values[:__SLUG__] || %{})["#{input}"]>
        )
      end)

    inputs =
      inputs <>
        Enum.map_join(
          files(operation),
          "",
          &file_control(base, operation, &1, ~s("__SLUG__-#{&1}"))
        )

    fields = linked(operation, Enum.map_join(operation.inputs, " ", &shown(operation, &1)))

    ~s'''
          <form id="__SLUG__" #{class(:form)} #{submit(base, operation)}>
    #{hidden(base)}#{inputs}        <button type="submit" #{class(:button)}>#{LagrangeGen.humanize(operation.slug)}</button>
          </form>
          <ul :if={@records} data-generated="rows">
            <li :for={record <- @records} id={"__SLUG__-\#{record.id}"}>#{fields}</li>
          </ul>
    '''
  end

  defp form(base, %{kind: :update} = operation) when operation.inputs != [] do
    if toggle?(operation), do: toggle(base, operation), else: rows(base, operation)
  end

  defp form(base, operation), do: rows(base, operation)

  @doc "Whether `operation` is an update of true-or-false fields only, built as a toggle."
  def toggle?(%{kind: :update, inputs: [_ | _] = inputs} = operation),
    do: Enum.all?(inputs, &(field(operation, &1)["type"] == "boolean"))

  def toggle?(_operation), do: false

  defp toggle(:app, operation) do
    boxes =
      Enum.map_join(operation.inputs, "", fn input ->
        id = ~s({"__SLUG__-\#{record.id}-#{input}"})

        ~s[        <input type="checkbox" id=#{id} #{class(:checkbox)} phx-click="__SLUG__" phx-value-id={record.id} ] <>
          ~s[phx-value-#{input}={to_string(record.#{input} != true)} checked={record.#{input} == true} />\n] <>
          ~s[        <label for=#{id} #{class(:label)}>#{LagrangeGen.humanize(input)}</label>\n]
      end)

    ~s'''
          <div :for={record <- @records} id={"__SLUG__-\#{record.id}"} data-generated="toggle">
    #{boxes}      </div>
    '''
  end

  defp toggle(:site, operation) do
    buttons =
      Enum.map_join(operation.inputs, "", fn input ->
        ~s[        <button type="submit" #{class(:button)} name="#{input}" value={to_string(record.#{input} != true)} ] <>
          ~s[aria-pressed={to_string(record.#{input} == true)}>#{LagrangeGen.humanize(input)}</button>\n]
      end)

    ~s'''
          <form :for={record <- @records} id={"__SLUG__-\#{record.id}"} data-generated="toggle" #{class(:form)} #{submit(:site, operation)}>
    #{hidden(:site)}        <input type="hidden" name="id" value={record.id} />
    #{buttons}      </form>
    '''
  end

  defp rows(base, operation) do
    inputs =
      Enum.map_join(operation.inputs, "", fn input ->
        control(
          operation,
          input,
          ~s({"__SLUG__-\#{record.id}-#{input}"}),
          ~s[value(@values, record, "#{input}")]
        )
      end) <>
        Enum.map_join(
          files(operation),
          "",
          &file_control(base, operation, &1, ~s({"__SLUG__-\#{record.id}-#{&1}"}))
        )

    ~s'''
          <form :for={record <- @records} id={"__SLUG__-\#{record.id}"} #{class(:form)} #{submit(base, operation)}>
    #{hidden(base)}        <input type="hidden" name="id" value={record.id} />
    #{inputs}        <button type="submit" #{class(:button)}>#{LagrangeGen.humanize(operation.slug)}</button>
          </form>
    '''
  end

  @input_types %{
    "integer" => ~s(type="number" step="1"),
    "decimal" => ~s(type="number" step="any"),
    "date" => ~s(type="date"),
    "datetime" => ~s(type="datetime-local")
  }

  defp control(operation, input, id, value) do
    field = field(operation, input)
    label = ~s(        <label for=#{id} #{class(:label)}>#{LagrangeGen.humanize(input)}</label>\n)

    case {Map.get(operation, :links, %{})[input], field["type"], field["values"]} do
      {%{label: shown}, _type, _values} ->
        unpinned = ~s|:if={not Map.has_key?(@pinned, "#{input}")}|

        ~s|        <input :if={Map.has_key?(@pinned, "#{input}")} type="hidden" name="#{input}" value={@pinned["#{input}"]} />\n| <>
          ~s(        <label #{unpinned} for=#{id} #{class(:label)}>#{LagrangeGen.humanize(input)}</label>\n) <>
          ~s(        <select #{unpinned} id=#{id} #{class(:select)} name="#{input}">\n) <>
          ~s(          <option value="" selected={#{value} in [nil, ""]}></option>\n) <>
          "          <option :for={link <- @links[\"#{input}\"] || []} value={link.id} " <>
          "selected={#{value} == to_string(link.id)}>{link.#{shown}}</option>\n" <>
          ~s(        </select>\n)

      other ->
        label <> unlinked(other, input, id, field, value)
    end
  end

  defp unlinked(kind, input, id, field, value) do
    case kind do
      {nil, "boolean", _values} ->
        ~s(        <input type="hidden" name="#{input}" value="false" />\n) <>
          ~s(        <input type="checkbox" id=#{id} #{class(:checkbox)} name="#{input}" value="true" checked={#{value} == "true"} />\n)

      {nil, "member", _values} ->
        ~s(        <select id=#{id} #{class(:select)} name="#{input}">\n) <>
          ~s(          <option value="" selected={#{value} in [nil, ""]}>Nobody</option>\n) <>
          "          <option :for={member <- @links[\"#{input}\"] || []} value={member.id} " <>
          "selected={#{value} == to_string(member.id)}>{member.email}</option>\n" <>
          ~s(        </select>\n)

      {nil, "text", _values} ->
        ~s(        <textarea id=#{id} #{class(:textarea)} name="#{input}">{#{value}}</textarea>\n)

      {nil, "choice", [_ | _] = values} ->
        blank =
          if field["required"] == true,
            do: "",
            else: ~s(          <option value="" selected={#{value} in [nil, ""]}></option>\n)

        options =
          Enum.map_join(values, fn choice ->
            ~s(          <option value="#{choice}" selected={#{value} == "#{choice}"}>#{LagrangeGen.humanize(choice)}</option>\n)
          end)

        ~s(        <select id=#{id} #{class(:select)} name="#{input}">\n#{blank}#{options}        </select>\n)

      {nil, type, _values} ->
        ~s(        <input #{Map.get(@input_types, type, ~s(type="text"))} id=#{id} #{class(:input)} name="#{input}" value={#{value}} />\n)
    end
  end

  defp linked(%{record: "/" <> _table = at}, fields),
    do: ~s(<a href={"#{at}/" <> record.id}>#{fields}</a>)

  defp linked(_operation, fields), do: fields

  defp shown(operation, input) do
    case field(operation, input) do
      %{"type" => "choice", "values" => [_ | _]} ->
        "{record.#{input} && Phoenix.Naming.humanize(record.#{input})}"

      _field ->
        "{record.#{input}}"
    end
  end

  defp field(operation, input), do: operation |> Map.get(:fields, %{}) |> Map.get(input, %{})

  defp submit(:app, operation) do
    changed = if files(operation) == [], do: "", else: ~s( phx-change="uploading")
    ~s(phx-submit="#{operation.slug}") <> changed
  end

  defp submit(:site, operation) do
    multipart = if files(operation) == [], do: "", else: ~s( enctype="multipart/form-data")
    ~s(method="post" action="#{LagrangeApp.Naming.operation_path(operation.slug)}") <> multipart
  end

  defp files(operation), do: Map.get(operation, :files, [])

  defp file_control(:app, _operation, input, _id) do
    upload = ~s(@uploads[:#{input}])

    ~s(        <label :if={#{upload}} for={#{upload}.ref} #{class(:label)}>#{LagrangeGen.humanize(input)}</label>\n) <>
      ~s(        <.live_file_input :if={#{upload}} upload={#{upload}} #{class(:input)} />\n)
  end

  defp file_control(:site, operation, input, id) do
    accept =
      case field(operation, input)["types"] do
        [_ | _] = types ->
          ~s( accept="#{Enum.map_join(types, ",", &if(String.contains?(&1, "/"), do: &1, else: "." <> &1))}")

        _any ->
          ""
      end

    ~s(        <label for=#{id} #{class(:label)}>#{LagrangeGen.humanize(input)}</label>\n) <>
      ~s(        <input type="file" id=#{id} #{class(:input)} name="#{input}"#{accept} />\n)
  end

  defp class(part), do: ~s|class={FormStyle.class(:#{part})}|

  defp hidden(:app), do: ""

  defp hidden(:site) do
    ~s'''
            <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
            <input type="hidden" name="_page" value={@page} />
            <input type="hidden" name="_return" value={@return_to} />
    '''
  end

  defp helpers(%{kind: :update}) do
    ~S'''

      defp value(values, record, input) do
        case values[:__SLUG__] do
          %{^input => value} -> value
          _not_refused -> record |> Map.get(String.to_existing_atom(input)) |> shown()
        end
      end

      defp shown(%DateTime{} = at), do: at |> DateTime.to_naive() |> shown()
      defp shown(%NaiveDateTime{} = at), do: at |> NaiveDateTime.to_iso8601() |> binary_part(0, 16)
      defp shown(value), do: to_string(value)
    '''
  end

  defp helpers(_operation), do: ""
end
