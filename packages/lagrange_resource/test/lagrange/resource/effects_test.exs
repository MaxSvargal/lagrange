defmodule Lagrange.Resource.EffectsTest do
  @moduledoc "`platform/FR-021`: an effect declaration the outbox cannot honour is refused at compile time, naming the resource."
  use ExUnit.Case, async: true

  alias Lagrange.Resource.Test.Compile

  defmodule Target do
    @moduledoc false
    @behaviour Lagrange.Resource.Effect

    @impl true
    def run(_payload, _context), do: :ok
  end

  @tag subject: "platform/FR-021/refused"
  test "an effect outside a transaction, on an unknown action or with no run/2 is refused" do
    for {declaration, message} <- [
          {"effect(:notify, on: [:touch], run: #{inspect(Target)})", "outside a transaction"},
          {"effect(:notify, on: [:nowhere], run: #{inspect(Target)})", ":nowhere"},
          {"effect(:notify, on: [:create], run: Enum)", "run/2"}
        ] do
      {module, result} = compile(declaration)
      assert {:error, error} = result, declaration
      assert Exception.message(error) =~ message
      assert Exception.message(error) =~ inspect(module)
    end
  end

  @tag subject: "platform/FR-021/accepted"
  test "an effect on a transactional action compiles" do
    assert {_module, {:ok, _}} =
             compile("effect(:notify, on: [:create], run: #{inspect(Target)})")
  end

  defp compile(declaration) do
    module = Compile.unique(__MODULE__)

    source = """
    defmodule #{inspect(module)} do
      use Ash.Resource,
        domain: nil,
        data_layer: AshPostgres.DataLayer,
        extensions: [Lagrange.Resource, Lagrange.Resource.Effects]

      postgres do
        table("effects_fixtures")
        repo(Lagrange.Resource.TestRepo)
      end

      tenant_isolation do
        isolated?(false)
        reason("a test fixture")
      end

      effects do
        #{declaration}
      end

      attributes do
        uuid_v7_primary_key(:id)
      end

      actions do
        defaults([:read, :create])

        update :touch do
          transaction?(false)
        end
      end
    end
    """

    {module, Compile.compile(source, module)}
  end
end
