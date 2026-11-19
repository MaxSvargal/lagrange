defmodule Lagrange.Resource.SecretsTest do
  @moduledoc """
  `platform/FR-279`: a declared secret is stored encrypted with a fresh nonce
  per write, and a tampered value is refused with an error naming the
  resource and attribute.
  """
  use Lagrange.Resource.Test.DataCase

  alias Lagrange.Resource.Secrets.{Encrypted, Error, Sealed}
  alias Lagrange.Resource.TestRepo

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Fixture do
    @moduledoc false
    use Ash.Resource,
      domain: Domain,
      data_layer: AshPostgres.DataLayer

    postgres do
      table("secret_fixtures")
      repo(Lagrange.Resource.TestRepo)
    end

    attributes do
      uuid_primary_key(:id)

      attribute(:api_key, Encrypted,
        constraints: [aad: "Lagrange.Resource.SecretsTest.Fixture.api_key"],
        sensitive?: true,
        public?: true
      )
    end

    actions do
      defaults([:read, create: [:api_key]])
    end
  end

  defp create(api_key),
    do: Fixture |> Ash.Changeset.for_create(:create, %{api_key: api_key}) |> Ash.create!()

  defp stored(id) do
    %{rows: [[value]]} =
      TestRepo.query!("SELECT api_key FROM secret_fixtures WHERE id = $1", [Ecto.UUID.dump!(id)])

    value
  end

  @tag scenario: "platform/FR-279/S1"
  @tag subject: "platform/FR-279/S1/the-row-holds-no-plaintext"
  test "the row holds no plaintext, and equal values hold different columns" do
    first = create("k-123")
    second = create("k-123")

    [one, two] = [stored(first.id), stored(second.id)]

    for column <- [one, two] do
      refute column =~ "k-123"
      refute Base.decode64!(column) =~ "k-123"
    end

    refute one == two
    assert {:ok, "k-123"} = Encrypted.open(Ash.get!(Fixture, first.id).api_key)
    assert %Sealed{} = first.api_key
    refute inspect(first) =~ "k-123"
    refute inspect(first.api_key) =~ one
  end

  @tag scenario: "platform/FR-279/S2"
  @tag subject: "platform/FR-279/S2/a-flipped-byte-is-refused"
  test "a flipped byte is refused with an error naming the resource and api_key" do
    record = create("k-123")
    raw = record.id |> stored() |> Base.decode64!()
    last = byte_size(raw) - 1
    <<head::binary-size(^last), byte>> = raw
    tampered = Base.encode64(head <> <<Bitwise.bxor(byte, 1)>>)

    TestRepo.query!("UPDATE secret_fixtures SET api_key = $1 WHERE id = $2", [
      tampered,
      Ecto.UUID.dump!(record.id)
    ])

    assert {:error, %Error{} = error} = Encrypted.open(Ash.get!(Fixture, record.id).api_key)
    message = Exception.message(error)
    assert message =~ "Lagrange.Resource.SecretsTest.Fixture"
    assert message =~ "api_key"
    refute message =~ "k-123"
  end

  @tag scenario: "platform/FR-279/S2"
  @tag subject: "platform/FR-279/S2/a-ciphertext-moved-to-another-column-is-refused"
  test "a ciphertext copied to another column does not open there" do
    sealed = create("k-123").api_key
    moved = %{sealed | aad: "Lagrange.Resource.SecretsTest.Fixture.other"}

    assert {:error, %Error{field: "other", reason: :unreadable}} = Encrypted.open(moved)
  end
end
