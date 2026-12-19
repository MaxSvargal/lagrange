if Mix.env() == :test do
  defmodule Lagrange.Examples.RelationLaws do
    @moduledoc """
    The property each declared relation of a `verification` section derives
    (`verification/FR-1244`), as the product's member of a fresh tenant, over
    documents drawn with their lines (`verification/FR-10454`).
    `commutes [:a, :b]`: two drawn documents, each with one of the actions,
    run in both orders from one state, leave the same rows of the
    tenant-scoped resources of the domain, of the resources its
    relationships reach and of `on:`. `conserves :m, over: [:a]`: the
    sum of `m` over the tenant's rows is the same before and after a drawn
    sequence of the actions; a uuid argument is given the id of another
    drawn row. An action that refuses in both orders, or in a sequence,
    proves nothing; draws of which none ran fail, and with `on:`, draws
    of which none moved a row of it. A failing draw prints the shrunk
    documents or sequence.
    """
    @moduledoc tier: :internal

    alias Ash.Resource.Info
    alias Lagrange.Examples.{Generator, Given, Properties, Runner, TenantRows}
    alias Lagrange.Resource.Verification.{Commutes, Conserves}

    @uuids [Ash.Type.UUID, Ash.Type.UUIDv7]

    @doc "Checks `law` of `resource`; `:ok`, or raises with the shrunk draw."
    @spec check(module(), Commutes.t() | Conserves.t(), map(), keyword()) :: :ok
    def check(resource, law, context, opts \\ []) do
      built = Given.base(:member, opts[:product])
      pinned = Given.references(resource, built.tenant)
      ran = :counters.new(1, [])
      compared = TenantRows.compared(resource, law.on)
      moved = :counters.new(1, [])

      setting = %{
        resource: resource,
        built: built,
        pinned: pinned,
        ran: ran,
        compared: compared,
        moves: law.on,
        moved: moved
      }

      Properties.check(
        subject(resource, law),
        draws(law, setting),
        context,
        &reproduce(law, &1),
        &run(law, &1, setting)
      )

      if :counters.get(ran, 1) == 0 do
        raise ExUnit.AssertionError,
          message:
            "#{subject(resource, law)}: no draw ran in #{Properties.runs()} runs, " <>
              "every one was refused"
      end

      TenantRows.moved!(subject(resource, law), law.on, moved)
    end

    @doc "The subject key of `law`."
    @spec subject(module(), Commutes.t() | Conserves.t()) :: String.t()
    def subject(resource, %Commutes{actions: actions}),
      do: "#{inspect(resource)}/commutes #{inspect(actions)}"

    def subject(resource, %Conserves{measure: measure}),
      do: "#{inspect(resource)}/conserves #{inspect(measure)}"

    defp draws(%Commutes{actions: actions}, setting) do
      document =
        StreamData.bind(StreamData.member_of(actions), fn action ->
          StreamData.fixed_map(%{
            action: StreamData.constant(action),
            row: Generator.document(setting.resource, setting.pinned),
            input: Generator.input(setting.resource, action, setting.pinned)
          })
        end)

      StreamData.fixed_map(%{documents: StreamData.list_of(document, length: 2)})
    end

    defp draws(%Conserves{over: actions}, setting) do
      command =
        StreamData.bind(StreamData.member_of(actions), fn action ->
          StreamData.fixed_map(%{
            action: StreamData.constant(action),
            row: StreamData.integer(0..1),
            input: Generator.input(setting.resource, action, setting.pinned)
          })
        end)

      StreamData.fixed_map(%{
        rows: StreamData.list_of(Generator.document(setting.resource, setting.pinned), length: 2),
        commands: StreamData.list_of(command, min_length: 1, max_length: 4)
      })
    end

    defp run(%Commutes{}, %{documents: documents}, setting) do
      documents =
        for {document, at} <- Enum.with_index(documents, 1),
            do: document |> Map.put(:at, at) |> Map.put(:seeded, seed(document.row, setting))

      before = TenantRows.records(setting.compared, setting.built)
      post = fn order -> Enum.map(order, &post(&1, setting)) end
      [{first, left}, {second, right}] = trials(setting.compared, setting, documents, post)
      moved(setting, left, before)

      cond do
        Enum.all?(first ++ second, &(&1 != :ok)) -> :ok
        left == right and Enum.sort(first) == Enum.sort(second) -> ran(setting)
        true -> {:error, differs(documents, {first, left}, {second, right})}
      end
    end

    # Each draw runs from one state: its rows are undone, so the tenant does not grow.
    defp run(%Conserves{} = law, draw, setting) do
      case TenantRows.trial(setting.compared, setting.built, fn ->
             conserve(law, draw, setting)
           end) do
        {{:error, _why} = failed, _rows} -> failed
        _kept -> :ok
      end
    end

    defp conserve(%Conserves{measure: measure}, draw, setting) do
      rows = Enum.map(draw.rows, &seed(&1, setting))
      before = sum(measure, setting)
      held = TenantRows.records(setting.compared, setting.built)
      results = Enum.map(draw.commands, &command(&1, rows, setting))
      now = sum(measure, setting)

      moved(
        setting,
        TenantRows.rows(TenantRows.records(setting.compared, setting.built), held),
        held
      )

      cond do
        not Decimal.equal?(before, now) ->
          {:error,
           "conserves #{inspect(measure)}: the sum over the tenant was #{before} before " <>
             "#{Enum.map_join(draw.commands, ", ", &inspect(&1.action))} and #{now} after"}

        :ok in results ->
          ran(setting)

        true ->
          :ok
      end
    end

    defp trials(resources, setting, documents, post) do
      for order <- [documents, Enum.reverse(documents)],
          do: TenantRows.trial(resources, setting.built, fn -> post.(order) end)
    end

    defp moved(setting, rows, before) do
      if TenantRows.moved?(rows, before, setting.moves), do: :counters.add(setting.moved, 1, 1)
    end

    defp ran(setting) do
      :counters.add(setting.ran, 1, 1)
      :ok
    end

    defp differs(documents, {first, left}, {second, right}) do
      [one, two] = Enum.map(documents, &"document #{&1.at} (#{inspect(&1.action)})")

      "does not commute: #{one} then #{two} answered #{inspect(first)} and left " <>
        "#{TenantRows.show(TenantRows.missing(left, right))}; #{two} then #{one} answered " <>
        "#{inspect(second)} and left #{TenantRows.show(TenantRows.missing(right, left))}"
    end

    defp seed(row, setting), do: Given.document(setting.resource, row, setting.built.tenant)

    defp post(document, setting),
      do: call(document.action, document.seeded, document.input, setting)

    defp command(command, rows, setting) do
      record = Enum.at(rows, command.row)
      others = others(setting.resource, command.action, rows, record)
      call(command.action, record, Map.merge(command.input, others), setting)
    end

    # A uuid argument names another drawn row: the next after the action's own.
    defp others(resource, name, rows, record) do
      action = Info.action(resource, name)
      rest = if action.type in [:update, :destroy], do: rows -- [record], else: rows

      action.arguments
      |> Enum.filter(&(&1.public? and &1.type in @uuids))
      |> Enum.with_index()
      |> Map.new(fn {argument, at} ->
        {argument.name, Enum.at(rest, rem(at, length(rest))).id}
      end)
    end

    # The record is read again, so a sequence moves on from what it wrote.
    defp call(action, record, input, setting) do
      with {:ok, record} <- current(record, setting),
           example = %{key: "#{action}", on: :row, values: %{input: input}},
           {:ok, _result} <-
             Runner.action(
               setting.resource,
               action,
               example,
               Map.put(setting.built, :row, record)
             ) do
        :ok
      else
        {:error, %Ash.Error.Invalid{}} -> :refused
        {:error, error} when is_exception(error) -> raise error
        refused -> refused
      end
    end

    defp current(record, setting) do
      key = Map.take(record, Info.primary_key(setting.resource))
      Ash.get(setting.resource, key, scope: setting.built.scope, authorize?: false)
    end

    defp sum(measure, setting) do
      load = if Info.attribute(setting.resource, measure), do: [], else: [measure]

      [setting.resource]
      |> TenantRows.records(setting.built)
      |> Ash.load!(load, scope: setting.built.scope, authorize?: false)
      |> total(measure)
    end

    # Exact at any size: the default context rounds to 28 digits.
    defp total(rows, measure) do
      Decimal.Context.with(%Decimal.Context{precision: 1000}, fn ->
        Enum.reduce(rows, Decimal.new(0), &Decimal.add(decimal(Map.get(&1, measure)), &2))
      end)
    end

    defp decimal(nil), do: Decimal.new(0)
    defp decimal(%Decimal{} = value), do: value
    defp decimal(value) when is_integer(value), do: Decimal.new(value)
    defp decimal(value) when is_float(value), do: Decimal.from_float(value)

    defp reproduce(%Commutes{}, draw) do
      draw.documents
      |> Enum.with_index(1)
      |> Enum.map_join("\n", fn {document, at} ->
        "Document #{at}: #{inspect(document.action)} of #{show(document.row)} with #{show(document.input)}"
      end)
      |> Kernel.<>("\nOrders: document 1, document 2; document 2, document 1")
    end

    defp reproduce(%Conserves{}, draw) do
      commands =
        Enum.map_join(draw.commands, "\n", fn command ->
          "#{inspect(command.action)} on row #{command.row + 1} with #{show(command.input)}"
        end)

      "Rows: #{show(draw.rows)}\nSequence:\n#{commands}"
    end

    defp show(value), do: inspect(value, limit: :infinity, printable_limit: :infinity)
  end
end
