defmodule Lagrange.Resource.SecretsTest do
  @moduledoc """
  `platform/FR-279`: a declared secret is stored encrypted with a fresh nonce
  per write, and a tampered value is refused with an error naming the
  resource and attribute. `platform/FR-281`: no read returns it.
  `platform/FR-283`: the declaration alone does it, and a wrong one fails
  the compile.
  """
  use Lagrange.Resource.Test.DataCase

  require Ash.Query
  require Lagrange.Resource.Secrets

  alias Lagrange.Resource.Secrets
  alias Lagrange.Resource.Secrets.{Encrypted, Error, Sealed}
  alias Lagrange.Resource.Test.Compile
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
      data_layer: AshPostgres.DataLayer,
      extensions: [Lagrange.Resource.Secrets]

    postgres do
      table("secret_fixtures")
      repo(Lagrange.Resource.TestRepo)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:api_key, :string)
    end

    actions do
      defaults([:read, create: [:api_key]])
    end

    secrets do
      secret(:api_key)
    end
  end

  defmodule Token do
    @moduledoc false
    use Ash.Resource,
      domain: Domain,
      data_layer: AshPostgres.DataLayer,
      extensions: [Lagrange.Resource.Secrets]

    postgres do
      table("secret_tokens")
      repo(Lagrange.Resource.TestRepo)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:token, :string, allow_nil?: false)
      attribute(:settings, :map)
    end

    actions do
      defaults([:read, create: [:token, :settings]])
    end

    secrets do
      secret(:token)
      secret(:settings)
    end
  end

  defp create(api_key),
    do: Fixture |> Ash.Changeset.for_create(:create, %{api_key: api_key}) |> Ash.create!()

  defp selected(resource, id, field) do
    resource
    |> Ash.Query.filter(id == ^id)
    |> Ash.Query.select([field])
    |> Ash.read_one!()
    |> Map.fetch!(field)
  end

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
    assert {:ok, "k-123"} = Encrypted.open(selected(Fixture, first.id, :api_key))
    sealed = selected(Fixture, first.id, :api_key)
    assert %Sealed{} = sealed
    refute inspect(first, structs: false) =~ "k-123"
    refute inspect(sealed) =~ one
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

    assert {:error, %Error{} = error} = Encrypted.open(selected(Fixture, record.id, :api_key))
    message = Exception.message(error)
    assert message =~ "Lagrange.Resource.SecretsTest.Fixture"
    assert message =~ "api_key"
    refute message =~ "k-123"
  end

  @tag scenario: "platform/FR-279/S2"
  @tag subject: "platform/FR-279/S2/a-ciphertext-moved-to-another-column-is-refused"
  test "a ciphertext copied to another column does not open there" do
    sealed = selected(Fixture, create("k-123").id, :api_key)
    moved = %{sealed | aad: "Lagrange.Resource.SecretsTest.Fixture.other"}

    assert {:error, %Error{field: "other", reason: :unreadable}} = Encrypted.open(moved)
  end

  @tag scenario: "platform/FR-281/S1"
  @tag subject: "platform/FR-281/S1/a-read-by-the-owner-returns-no-value"
  test "a read that selects the secret, by an owner, returns no value" do
    record = create("k-123")
    owner = %{id: Ash.UUID.generate(), role: :owner}

    read =
      Fixture
      |> Ash.Query.filter(id == ^record.id)
      |> Ash.Query.select([:api_key])
      |> Ash.read!(actor: owner)

    assert [%Fixture{api_key: %Sealed{}}] = read
    refute inspect(read, limit: :infinity, structs: false) =~ "k-123"
    assert [%Fixture{api_key: %Ash.NotLoaded{}}] = Ash.read!(Fixture, actor: owner)
    refute Ash.Resource.Info.public_attribute(Fixture, :api_key)
  end

  @tag scenario: "platform/FR-283/S1"
  @tag subject: "platform/FR-283/S1/a-declaration-alone-encrypts"
  test "a declaration alone encrypts, hides and keeps the value" do
    token =
      Token
      |> Ash.Changeset.for_create(:create, %{token: "t-456", settings: %{"region" => "eu"}})
      |> Ash.create!()

    %{rows: [[column, settings]]} =
      TestRepo.query!("SELECT token, settings FROM secret_tokens WHERE id = $1", [
        Ecto.UUID.dump!(token.id)
      ])

    refute column =~ "t-456"
    refute settings =~ "eu"
    refute inspect(token, structs: false) =~ "t-456"

    attribute = Ash.Resource.Info.attribute(Token, :token)
    assert attribute.type == Encrypted
    assert attribute.sensitive?
    refute attribute.public?
    refute attribute.select_by_default?

    assert {:ok, "t-456"} = Encrypted.open(selected(Token, token.id, :token))
    assert {:ok, %{"region" => "eu"}} = Encrypted.open(selected(Token, token.id, :settings))
  end

  for {label, attribute, declared, message} <- [
        {"an unknown attribute", "attribute(:password, :string)", ":pasword",
         "declares secret :pasword, but has no attribute pasword"},
        {"a type that cannot be encrypted", "attribute(:pasword, :integer)", ":pasword",
         "declares secret :pasword, whose type Ash.Type.Integer cannot be encrypted"}
      ] do
    @tag scenario: "platform/FR-283/S2"
    @tag subject: "platform/FR-283/S2/#{label}"
    test "#{label} fails the compile, naming the resource and the attribute" do
      module = Compile.unique(__MODULE__)

      source = """
      defmodule #{inspect(module)} do
        use Ash.Resource,
          domain: #{inspect(Domain)},
          data_layer: Ash.DataLayer.Ets,
          extensions: [Lagrange.Resource.Secrets]

        attributes do
          uuid_primary_key(:id)
          #{unquote(attribute)}
        end

        secrets do
          secret(#{unquote(declared)})
        end
      end
      """

      assert {:error, error} = Compile.compile(source, module)
      assert Exception.message(error) =~ inspect(module)
      assert Exception.message(error) =~ unquote(message)
    end
  end

  defp watch_reveals(id) do
    test = self()
    handler = "secret-reveal-#{System.unique_integer([:positive])}"

    :ok =
      :telemetry.attach(
        handler,
        [:lagrange, :secret, :reveal],
        fn _event, measurements, metadata, _config ->
          if metadata.id == id, do: send(test, {:revealed, measurements, metadata})
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  @tag scenario: "platform/FR-281/S2"
  @tag subject: "platform/FR-281/S2/reveal-is-observable-without-the-value"
  test "reveal returns the value, and one event names who asked without it" do
    record = create("k-123")
    watch_reveals(record.id)

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        send(self(), {:result, Secrets.reveal(record, :api_key)})
      end)

    assert_received {:result, {:ok, "k-123"}}
    assert_received {:revealed, measurements, metadata}

    assert %{resource: Fixture, field: :api_key, caller: __MODULE__, result: :ok} = metadata
    assert metadata.id == record.id
    refute_received {:revealed, _, _}
    refute inspect({measurements, metadata}, limit: :infinity, structs: false) =~ "k-123"
    refute log =~ "k-123"
  end

  @tag scenario: "platform/FR-281/S2"
  @tag subject: "platform/FR-281/S2/a-refused-reveal-is-observable-without-the-value"
  test "a reveal that does not open answers an error, records it, and holds no value" do
    record = create("k-123")
    watch_reveals(record.id)

    TestRepo.query!("UPDATE secret_fixtures SET api_key = $1 WHERE id = $2", [
      Base.encode64(:crypto.strong_rand_bytes(40)),
      Ecto.UUID.dump!(record.id)
    ])

    assert {:error, %Error{field: "api_key"} = error} = Secrets.reveal(record, :api_key)
    assert_received {:revealed, _, %{result: :error}}
    refute Exception.message(error) =~ "k-123"
    assert_raise Error, fn -> Secrets.reveal!(record, :api_key) end
    assert_raise ArgumentError, ~r/declares no secret :id/, fn -> Secrets.reveal(record, :id) end
    assert Secrets.declared(Token) == [:token, :settings]
    assert Secrets.declared(Domain) == []
  end
end
