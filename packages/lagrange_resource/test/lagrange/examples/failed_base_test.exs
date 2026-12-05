defmodule Lagrange.Examples.FailedBaseTest do
  @moduledoc "`verification/FR-9113`: a base example that fails is reported once, as the cause."
  # protects: verification/FR-9113
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  @fx "Lagrange.Examples.FailedBaseTest.Fx"

  defp order(name, change) do
    """
    defmodule #{@fx}.#{name} do
      use Ash.Resource,
        domain: #{@fx}.Domain,
        data_layer: Ash.DataLayer.Ets,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Lagrange.Resource, Lagrange.Resource.Verification]

      ets do
        private?(true)
      end

      tenant_isolation do
        isolated?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:title, :string, allow_nil?: false, public?: true, constraints: [max_length: 80])
      end

      actions do
        defaults([:read])

        create :place do
          accept([:tenant_id, :title])
          change(#{@fx}.#{change})
        end
      end

      policies do
        policy action_type(:create) do
          authorize_if(Lagrange.Resource.Test.ExamplesProduct.ClerkOfRow)
        end

        policy action_type(:read) do
          authorize_if(expr(tenant_id == ^actor(:company_id)))
        end
      end
    end
    """
  end

  defp suite(name, resource) do
    """
    defmodule #{@fx}.#{name} do
      use Lagrange.Examples.Domain,
        domain: #{@fx}.Domain,
        resources: [#{@fx}.#{resource}],
        product: Lagrange.Resource.Test.ExamplesProduct,
        derive: [:constraints, :read_back],
        register: false
    end
    """
  end

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "RaisingSuite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Raise do
        use Ash.Resource.Change

        def change(changeset, _opts, _context),
          do: raise(Ash.Error.Query.NotFound, resource: changeset.resource)
      end

      defmodule #{@fx}.Truncate do
        use Ash.Resource.Change

        def change(changeset, _opts, _context) do
          title = changeset.params["title"] || changeset.params[:title] || ""

          %{changeset | errors: [], valid?: true}
          |> Ash.Changeset.force_change_attribute(:title, String.slice(to_string(title), 0, 80))
        end
      end

      #{order("Order", "Raise")}
      #{order("TruncatedOrder", "Truncate")}

      #{suite("RaisingSuite", "Order")}
      #{suite("TruncatingSuite", "TruncatedOrder")}
      """)
    end

    :ok
  end

  defp companion(suite, resource),
    do:
      Module.concat([
        @fx,
        suite,
        "#{@fx}.#{resource}" |> String.replace(".", ""),
        "Place"
      ])

  # A nested run of the companion's tests: each in a process of its own, in
  # the order `seed` shuffles them to, as ExUnit runs a module's tests. The
  # base outcome is forgotten first, as a fresh run starts without it.
  defp run_suite(companion, seed) do
    Lagrange.Examples.Generated.forget(companion)
    :rand.seed(:exsss, {seed, seed, seed})

    for test <- Enum.shuffle(companion.__ex_unit__().tests), into: %{} do
      {test.tags.subject, run_test(companion, test)}
    end
  end

  defp run_test(companion, test) do
    fn ->
      try do
        context = Map.merge(test.tags, %{test: test.name, module: companion})
        context = companion.__ex_unit__(:setup, context)
        apply(companion, test.name, [context])
        :passed
      rescue
        error -> {:failed, Exception.message(error)}
      end
    end
    |> Task.async()
    |> Task.await(60_000)
  end

  defp key(resource, example), do: "#{@fx}.#{resource}.place/#{example}"

  @tag scenario: "verification/FR-9113/S1"
  test "one failing base names itself in every derived failure" do
    companion = companion("RaisingSuite", "Order")
    base = key("Order", :generated)

    for seed <- [1, 7] do
      results = run_suite(companion, seed)

      assert {:failed, message} = results[base]
      assert message =~ "NotFound"

      for example <- [:another_tenant, :"title/max_length", :read_back] do
        assert {:failed, message} = results[key("Order", example)], "#{example}, seed #{seed}"
        assert message =~ base, "#{example}, seed #{seed}: #{message}"
        assert message =~ "NotFound", "#{example}, seed #{seed}: #{message}"
        refute message =~ "expected the invalid error", "#{example}, seed #{seed}: #{message}"
      end
    end
  end

  @tag scenario: "verification/FR-9113/S2"
  test "a derived example of a passing base keeps its own failure" do
    companion = companion("TruncatingSuite", "TruncatedOrder")
    results = run_suite(companion, 3)

    assert results[key("TruncatedOrder", :generated)] == :passed
    assert {:failed, message} = results[key("TruncatedOrder", :"title/max_length")]
    assert message =~ "invalid error on :title"
    assert message =~ "a written row"
    refute message =~ key("TruncatedOrder", :generated)
  end
end
