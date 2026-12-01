defmodule Lagrange.Examples.DerivedLockTest do
  @moduledoc "`verification/FR-1236`: a derived test leaves only with its lock row."
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Info, Lock}

  @fx "Lagrange.Examples.DerivedLockTest.Fx"

  defp memo(name, constraints, policies \\ "") do
    authorizers = if policies == "", do: "", else: ", authorizers: [Ash.Policy.Authorizer]"

    """
    defmodule #{@fx}.#{name} do
      use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets#{authorizers}

      ets do
        private?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:title, :string, allow_nil?: false, public?: true#{constraints})
        attribute(:status, :atom, public?: true, constraints: [one_of: [:open, :closed]])
      end

      actions do
        defaults([:read])

        create :create do
          accept([:tenant_id, :title, :status])
        end
      end

      #{policies}
    end

    defmodule #{@fx}.#{name}Suite do
      use Lagrange.Examples.Domain,
        domain: #{@fx}.Domain,
        resources: [#{@fx}.#{name}],
        product: Lagrange.Resource.Test.ExamplesProduct,
        derive: [:constraints],
        register: false
    end
    """
  end

  @policies """
  policies do
    policy action_type(:create) do
      forbid_if(changing_attributes(status: [to: :closed]))
      authorize_if(always())
    end

    policy action_type(:read) do
      authorize_if(always())
    end
  end
  """

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Domain"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      #{memo("Memo", ", constraints: [max_length: 80]", @policies)}
      #{memo("Plain", "")}
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])
  defp memo, do: fx("Memo")

  # The keys the `Plain` suite derives, as if its resource were `Memo` with
  # its `max_length` and its `forbid_if` deleted.
  defp without_limit do
    for key <- fx("PlainSuite").__lagrange_keys__(),
        do: String.replace(key, Info.key(fx("Plain")), Info.key(memo()))
  end

  defp written(path, keys, change \\ nil) do
    LagrangeTestKit.Env.with_env(%{
      "LAGRANGE_EXAMPLES_WRITE" => "1",
      "LAGRANGE_EXAMPLES_CHANGE" => change
    })

    result = Lock.check(path, [memo()], keys)

    LagrangeTestKit.Env.with_env(%{
      "LAGRANGE_EXAMPLES_WRITE" => nil,
      "LAGRANGE_EXAMPLES_CHANGE" => nil
    })

    result
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "verification/FR-1236/S1"
  test "a removed constraint fails through the lock until its row names a change",
       %{tmp_dir: tmp} do
    path = Path.join(tmp, "derived.lock")
    key = Info.key({memo(), :create}, :"title/max_length")
    assert key in fx("MemoSuite").__lagrange_keys__()
    assert :ok = written(path, fx("MemoSuite").__lagrange_keys__())

    assert {:error, failures} = Lock.check(path, [memo()], without_limit())
    assert failure = Enum.find(failures, &(&1 =~ key <> ":"))
    assert failure =~ "field `title`"
    assert {:error, _gone} = written(path, without_limit())

    assert :ok = written(path, without_limit(), "drop-the-title-limit")
    assert File.read!(path) =~ "#{key}  # change: drop-the-title-limit\n"
    assert :ok = Lock.check(path, [memo()], without_limit())
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "verification/FR-1236/S2"
  test "a new forbid_if policy joins the lock when it is written", %{tmp_dir: tmp} do
    path = Path.join(tmp, "derived.lock")
    key = Info.key({memo(), :create}, :status_closed)
    assert key in fx("MemoSuite").__lagrange_keys__()
    assert :ok = written(path, without_limit())
    refute File.read!(path) =~ key

    assert :ok = Lock.check(path, [memo()], fx("MemoSuite").__lagrange_keys__())
    assert :ok = written(path, fx("MemoSuite").__lagrange_keys__())
    assert File.read!(path) =~ key <> "\n"
    assert :ok = Lock.check(path, [memo()], fx("MemoSuite").__lagrange_keys__())
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Lagrange.Examples.Lock.check/3/a-missing-lock-file-fails"
  test "a lock path with no file fails naming the path, until the run writes it",
       %{tmp_dir: tmp} do
    path = Path.join(tmp, "derived.lock")
    keys = fx("MemoSuite").__lagrange_keys__()

    assert {:error, [failure]} = Lock.check(path, [memo()], keys)
    assert failure =~ "#{path}: no lock file"
    assert failure =~ "mix lagrange.examples.write"

    assert :ok = written(path, keys)
    assert :ok = Lock.check(path, [memo()], keys)
  end
end
