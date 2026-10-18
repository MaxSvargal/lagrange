defmodule Axonn.Resource.VerificationTest do
  @moduledoc """
  `verification/FR-004`, `verification/FR-005`: an `ensures` runs on update,
  read and generic actions; its verifier refuses an unknown action, a lambda,
  and `outcomes` with `untested`; a violation in an action that rolls back is
  still recorded.
  """
  # Sync: the tests switch the node-wide verification mode.
  use ExUnit.Case, async: false

  alias Axonn.Resource.Test.Compile
  alias Axonn.Resource.TestRepo

  defmodule Checks do
    @moduledoc false
    def never(_result, _source), do: false
  end

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Counter do
    @moduledoc false
    use Ash.Resource,
      domain: Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Axonn.Resource.Verification]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:n, :integer, allow_nil?: false, default: 0, public?: true)
    end

    actions do
      defaults([:read, create: [:n]])

      read(:listed)

      update :bump do
        accept([:n])
      end

      action :total, :integer do
        run(fn _input, _context -> {:ok, 7} end)
      end
    end

    verification do
      ensures(:bump, {Checks, :never})
      ensures(:listed, {Checks, :never})
      ensures(:total, {Checks, :never})
    end
  end

  defmodule Probe do
    @moduledoc false
    use Ash.Resource,
      domain: Domain,
      data_layer: AshPostgres.DataLayer,
      extensions: [Axonn.Resource.Verification]

    postgres do
      table("verification_probes")
      repo(Axonn.Resource.TestRepo)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:subject, :string, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read])

      create :fail do
        accept([:subject])
      end
    end

    changes do
      change(
        fn changeset, _context ->
          Ash.Changeset.after_action(changeset, fn _changeset, _record ->
            {:error, "rolled back"}
          end)
        end,
        on: [:create]
      )
    end

    verification do
      ensures(:fail, {Checks, :never})
    end
  end

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(TestRepo)
    old = Application.get_env(:axonn_resource, Axonn.Verification, [])
    on_exit(fn -> Application.put_env(:axonn_resource, Axonn.Verification, old) end)
    %{config: old}
  end

  defp mode(config, mode),
    do: Application.put_env(:axonn_resource, Axonn.Verification, Keyword.put(config, :mode, mode))

  defp counter, do: Counter |> Ash.Changeset.for_create(:create, %{n: 1}) |> Ash.create!()

  defp actions(record) do
    [
      fn -> record |> Ash.Changeset.for_update(:bump, %{n: 2}) |> Ash.update!() end,
      fn -> Counter |> Ash.Query.for_read(:listed) |> Ash.read!() end,
      fn -> Counter |> Ash.ActionInput.for_action(:total, %{}) |> Ash.run_action!() end
    ]
  end

  @tag subject: "verification/FR-004/runs"
  test "an ensures runs on update, read and generic actions, and recording keeps the result",
       %{config: config} do
    record = counter()
    mode(config, :assert)

    for action <- actions(record) do
      message =
        try do
          action.()
          "no violation"
        rescue
          error -> Exception.message(error)
        end

      assert message =~ "Checks.never/2 does not hold"
    end

    assert [_] = Ash.read!(Counter)

    mode(config, :record)
    assert [%{n: 2}, [_], 7] = Enum.map(actions(record), & &1.())
  end

  @tag subject: "verification/FR-005/rolled-back"
  test "a violation in an action that rolls back is still recorded, once per repeat",
       %{config: config} do
    mode(config, :record)

    for _ <- 1..2 do
      assert {:error, _} =
               Probe |> Ash.Changeset.for_create(:fail, %{subject: "probe"}) |> Ash.create()
    end

    assert [] = Ash.read!(Probe)

    assert [{"ensures"}, {"ensures"}] =
             TestRepo.query!(
               "SELECT \"check\" FROM recorded_violations WHERE subject = $1",
               ["#{inspect(Probe)}.fail"]
             ).rows
             |> Enum.map(&List.to_tuple/1)
  end

  for {label, declaration, message} <- [
        {"an unknown action", "outcomes(:nope, [:ok])",
         "outcomes names :nope, which is not an action"},
        {"a lambda", "ensures(:read, fn _, _ -> true end)",
         "ensures :read takes a {Module, :fun} reference"},
        {"outcomes with untested", ~s{outcomes(:read, [:ok])\n untested(:read, "why")},
         ":read declares both outcomes and untested"}
      ] do
    @tag subject: "verification/FR-004/refused/#{label}"
    test "the verifier refuses #{label}" do
      module = Compile.unique(__MODULE__)

      source = """
      defmodule #{inspect(module)} do
        use Ash.Resource,
          domain: #{inspect(Domain)},
          primary_read_warning?: false,
          data_layer: Ash.DataLayer.Ets,
          extensions: [Axonn.Resource.Verification]

        attributes do
          uuid_primary_key(:id)
        end

        actions do
          defaults([:read])
        end

        verification do
          #{unquote(declaration)}
        end
      end
      """

      assert {:error, %Spark.Error.DslError{} = error} = Compile.compile(source, module)
      assert Exception.message(error) =~ unquote(message)
    end
  end
end
