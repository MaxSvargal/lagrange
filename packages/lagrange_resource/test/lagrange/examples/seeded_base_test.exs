defmodule Lagrange.Examples.SeededBaseTest do
  @moduledoc """
  `verification/FR-9112`: a generated base runs once, in a process of its own, and draws the same
  rows under one seed whichever test asks for it first.
  """
  # protects: verification/FR-9112
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.Generated

  @fx "Lagrange.Examples.SeededBaseTest.Fx"
  @seen {__MODULE__, :title}

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Suite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Seen do
        use Ash.Resource.Change

        def change(changeset, _opts, _context) do
          :persistent_term.put(#{inspect(@seen)}, changeset.data.title)
          changeset
        end
      end

      defmodule #{@fx}.Label do
        use Ash.Resource,
          domain: #{@fx}.Domain,
          data_layer: Ash.DataLayer.Ets,
          authorizers: [Ash.Policy.Authorizer],
          extensions: [Lagrange.Resource]

        ets do
          private?(true)
        end

        tenant_isolation do
          isolated?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:title, :string, allow_nil?: false, public?: true, constraints: [trim?: false])
          attribute(:note, :string, public?: true)
        end

        identities do
          identity(:unique_title, [:tenant_id, :title], pre_check_with: #{@fx}.Domain)
        end

        actions do
          defaults([:read])

          update :annotate do
            accept([:note])
            require_atomic?(false)
            change(#{@fx}.Seen)
          end
        end

        policies do
          policy always() do
            authorize_if(expr(tenant_id == ^actor(:company_id)))
          end
        end
      end

      defmodule #{@fx}.Suite do
        use Lagrange.Examples.Domain,
          domain: #{@fx}.Domain,
          resources: [#{@fx}.Label],
          product: Lagrange.Resource.Test.ExamplesProduct,
          register: false
      end
      """)
    end

    :ok
  end

  defp companion,
    do: Module.concat([@fx, "Suite", "#{@fx}.Label" |> String.replace(".", ""), "Annotate"])

  # The base as a test seeded `seed` asks for it first: the outcome forgotten, as a fresh run.
  defp base_title(seed) do
    fn ->
      :rand.seed(:exsss, seed)
      Generated.forget(companion())
      :persistent_term.erase(@seen)
      assert Generated.outcome(companion(), %{}) == :ok
      :persistent_term.get(@seen)
    end
    |> Task.async()
    |> Task.await(60_000)
  end

  @tag subject: "verification/FR-9112/a-base-draws-from-the-run-seed"
  test "the generated base draws the same row whichever test asks for it first" do
    first = base_title({1, 2, 3})

    assert is_binary(first)
    assert first == base_title({4, 5, 6})
    assert first == base_title({7, 8, 9})
  end
end
