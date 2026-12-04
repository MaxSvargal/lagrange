defmodule Lagrange.Examples.DerivedLockTest.Fx do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Examples.DerivedLockTest.Fx.Memo)
    resource(Lagrange.Examples.DerivedLockTest.Fx.Plain)
  end
end

defmodule Lagrange.Examples.DerivedLockTest.Fx.Memo do
  @moduledoc "A memo with a `max_length` on its title and a `forbid_if` on closing it."
  use Ash.Resource,
    domain: Lagrange.Examples.DerivedLockTest.Fx,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, public?: true, allow_nil?: false)
    attribute(:title, :string, public?: true, allow_nil?: false, constraints: [max_length: 80])
    attribute(:status, :atom, public?: true, constraints: [one_of: [:open, :closed]])
  end

  actions do
    defaults([:read])

    create :create do
      primary?(true)
      accept([:tenant_id, :title, :status])
    end
  end

  policies do
    policy action_type(:create) do
      forbid_if(changing_attributes(status: [to: :closed]))
      authorize_if(always())
    end

    policy action_type(:read) do
      authorize_if(always())
    end
  end
end

defmodule Lagrange.Examples.DerivedLockTest.Fx.Plain do
  @moduledoc "The memo with its `max_length` and its `forbid_if` deleted."
  use Ash.Resource,
    domain: Lagrange.Examples.DerivedLockTest.Fx,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, public?: true, allow_nil?: false)
    attribute(:title, :string, public?: true, allow_nil?: false)
    attribute(:status, :atom, public?: true, constraints: [one_of: [:open, :closed]])
  end

  actions do
    defaults([:read])

    create :create do
      primary?(true)
      accept([:tenant_id, :title, :status])
    end
  end
end

defmodule Lagrange.Examples.DerivedLockTest do
  @moduledoc "`verification/FR-1236`: a derived test leaves only with its lock row."
  use ExUnit.Case, async: true

  alias Lagrange.Examples.{Domain, Info, Lock}
  alias Lagrange.Examples.DerivedLockTest.Fx

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp keys(resource) do
    {suites, _unbuildable, _skipped} =
      Domain.plan(Fx, __MODULE__,
        resources: [resource],
        product: Lagrange.Resource.Test.Shop.Product,
        constraints: true
      )

    for {_companion, _subject, examples} <- suites, meta <- examples, do: meta.key
  end

  # The keys of `Memo` after its `max_length` and its `forbid_if` are deleted.
  defp without_declarations do
    for key <- keys(Fx.Plain), do: String.replace(key, Info.key(Fx.Plain), Info.key(Fx.Memo))
  end

  defp owned, do: Domain.owned(Fx, [Fx.Memo])

  @tag subject: "verification/FR-1236/S1"
  test "a removed constraint fails through the lock, naming the key and the attribute",
       %{tmp_dir: dir} do
    path = Path.join(dir, "derived.lock")
    key = Info.key({Fx.Memo, :create}, :"title/max_length")
    assert key in keys(Fx.Memo)
    refute key in without_declarations()

    assert :ok = Lock.write(path, owned(), keys(Fx.Memo))
    assert :ok = Lock.check(path, owned(), keys(Fx.Memo))

    assert {:error, failures} = Lock.check(path, owned(), without_declarations())
    assert failure = Enum.find(failures, &String.starts_with?(&1, key <> ":"))
    assert failure =~ "field `title`, max_length"

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Lock.assert!(path, owned(), without_declarations())
      end

    assert error.message =~ key

    assert {:error, _still_gone} = Lock.write(path, owned(), without_declarations())
    assert :ok = Lock.write(path, owned(), without_declarations(), "drop-the-title-limit")
    assert File.read!(path) =~ "#{key}  # change: drop-the-title-limit\n"
    assert :ok = Lock.check(path, owned(), without_declarations())
  end

  @tag subject: "verification/FR-1236/S2"
  test "a new forbid_if policy joins the lock when it is written, and the run passes",
       %{tmp_dir: dir} do
    path = Path.join(dir, "derived.lock")
    key = Info.key({Fx.Memo, :create}, :status_closed)
    assert key in keys(Fx.Memo)

    assert :ok = Lock.write(path, owned(), without_declarations())
    refute File.read!(path) =~ key

    assert :ok = Lock.check(path, owned(), keys(Fx.Memo))
    assert :ok = Lock.write(path, owned(), keys(Fx.Memo))
    assert File.read!(path) =~ key <> "\n"
    assert :ok = Lock.check(path, owned(), keys(Fx.Memo))
  end

  @tag subject: "verification/FR-1236/rows-of-another-suite-s-subjects-are-not-this-suite-s"
  test "rows of another suite's subjects are not this suite's" do
    assert Enum.all?(owned(), &String.starts_with?(&1, Info.key(Fx.Memo) <> "."))
    refute Enum.any?(owned(), &String.starts_with?(&1, Info.key(Fx.Plain)))
  end
end
