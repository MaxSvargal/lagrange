defmodule Lagrange.Examples.RefusedBaseTest do
  @moduledoc """
  Finding 8 of the kit's verification: a policy that refuses the member a
  generated base runs as is skipped only where the access matrix pins the
  member's cells of the action as `refuse`. Unpinned, the summary still names
  the refusal (`verification/FR-9116`) and the base runs, failing with a
  message that names the policy.
  """
  # protects: verification/FR-9116
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Domain, Info}

  @fx "Lagrange.Examples.RefusedBaseTest.Fx"
  @matrix Path.join(__DIR__, "refused_base.matrix")

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Suite"])) do
      # The suite compiles in this process, so the pins it reads are this process's config.
      examples = Lagrange.Config.get_env(:lagrange_resource, Lagrange.Examples, [])

      LagrangeTestKit.Config.with_config(:lagrange_resource, [
        {Lagrange.Examples, Keyword.put(examples, :access_matrix, @matrix)}
      ])

      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Ledger do
        use Ash.Resource,
          domain: #{@fx}.Domain,
          data_layer: Ash.DataLayer.Ets,
          authorizers: [Ash.Policy.Authorizer]

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        end

        actions do
          defaults([:read])

          create :post do
            accept([:tenant_id])
          end

          create :close do
            accept([:tenant_id])
          end

          create :reopen do
            accept([:tenant_id])
          end
        end

        policies do
          policy action(:post) do
            description("only the bookkeeper posts to the ledger")
            forbid_if(always())
          end

          policy action([:close, :reopen]) do
            forbid_if(always())
          end

          policy action_type(:read) do
            authorize_if(always())
          end
        end
      end

      defmodule #{@fx}.Suite do
        use Lagrange.Examples.Domain,
          domain: #{@fx}.Domain,
          resources: [#{@fx}.Ledger],
          product: Lagrange.Resource.Test.ExamplesProduct,
          register: false
      end
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp skipped(action) do
    key = Info.key({fx("Ledger"), action})
    for {^key, reason} <- fx("Suite").__lagrange_skipped__(), do: reason
  end

  defp derived?(action) do
    key = Info.key({fx("Ledger"), action})
    Enum.any?(fx("Suite").__lagrange_keys__(), &String.starts_with?(&1, key <> "/"))
  end

  defp companion(action),
    do:
      Module.concat([
        fx("Suite"),
        "#{@fx}.Ledger" |> String.replace(".", ""),
        Macro.camelize("#{action}")
      ])

  # The base runs in a process of its own, as a test does; a failure comes back as
  # `{:failed, message}`.
  defp run_base(action) do
    fn ->
      try do
        Domain.run(companion(action), :generated, %{})
      rescue
        error in ExUnit.AssertionError -> {:failed, error.message}
      end
    end
    |> Task.async()
    |> Task.await(60_000)
  end

  @tag subject: "verification/FR-9116/an-unpinned-refusal-fails-naming-the-policy"
  test "a refusal the access matrix does not pin runs the base, which fails naming the policy" do
    assert [reason] = skipped(:post)
    assert reason =~ "a member is refused"
    assert reason =~ "pins no `refuse` for the member, so the base runs"
    assert derived?(:post)

    assert {:failed, message} = run_base(:post)
    assert message =~ "expected outcome :ok"
    assert message =~ "only the bookkeeper posts to the ledger"
  end

  @tag subject: "verification/FR-9116/a-pinned-refusal-stays-skipped"
  test "a refusal the access matrix pins for every member cell is skipped, naming the pin" do
    assert [reason] = skipped(:close)
    assert reason =~ "a member is refused"
    assert reason =~ "refused_base.matrix pins"
    refute derived?(:close)
  end

  @tag subject: "verification/FR-9116/a-member-row-that-allows-is-no-pin"
  test "a member cell the access matrix allows is no pin: the base runs and fails" do
    assert [reason] = skipped(:reopen)
    assert reason =~ "pins no `refuse` for the member"
    assert derived?(:reopen)
    assert {:failed, _message} = run_base(:reopen)
  end
end
