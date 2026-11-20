defmodule Lagrange.Resource.SecretsReencryptTest do
  @moduledoc """
  `platform/FR-282`: the rotation rewrites every declared secret from the
  previous key to the current one, changes nothing on a second run, and
  leaves a value it cannot open byte-identical, naming its resource and id.
  """
  # protects: a key rotation never loses or corrupts a stored secret
  use Lagrange.Resource.Test.DataCase

  import LagrangeTestKit.Config, only: [with_config: 2]

  require Lagrange.Resource.Secrets

  alias Lagrange.Resource.Secrets
  alias Lagrange.Resource.Secrets.Reencrypt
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

  @k1 Base.encode64(:binary.copy(<<1>>, 32))
  @k2 Base.encode64(:binary.copy(<<2>>, 32))
  @k3 Base.encode64(:binary.copy(<<3>>, 32))

  defp under(key, previous \\ nil) do
    keys = if previous, do: [key: key, previous_key: previous], else: [key: key]
    with_config(:lagrange_resource, [{Lagrange.Resource.Secrets, keys}])
  end

  defp fixture(api_key),
    do: Fixture |> Ash.Changeset.for_create(:create, %{api_key: api_key}) |> Ash.create!()

  defp token(token, settings) do
    Token
    |> Ash.Changeset.for_create(:create, %{token: token, settings: settings})
    |> Ash.create!()
  end

  defp stored(id) do
    %{rows: [[value]]} =
      TestRepo.query!("SELECT api_key FROM secret_fixtures WHERE id = $1", [Ecto.UUID.dump!(id)])

    value
  end

  defp counts(outcomes), do: Map.new(outcomes, &{&1.resource, {&1.rewritten, &1.current}})

  @tag scenario: "platform/FR-282/S1"
  @tag subject: "platform/FR-282/S1/rotation-rewrites-and-is-idempotent"
  test "a rotation rewrites both resources' secrets to the new key, and a second run rewrites none" do
    under(@k1)
    one = fixture("k-123")
    two = token("t-456", %{"region" => "eu"})

    under(@k2, @k1)
    resources = [Fixture, Token]
    assert {:ok, first} = Reencrypt.run(resources: resources)
    assert counts(first) == %{Fixture => {1, 0}, Token => {2, 0}}

    assert {:ok, second} = Reencrypt.run(resources: resources)
    assert counts(second) == %{Fixture => {0, 1}, Token => {0, 2}}

    under(@k2)
    assert Secrets.reveal!(one, :api_key) == "k-123"
    assert Secrets.reveal!(two, :token) == "t-456"
    assert Secrets.reveal!(two, :settings) == %{"region" => "eu"}
  end

  @tag scenario: "platform/FR-282/S2"
  @tag subject: "platform/FR-282/S2/an-unreadable-value-is-reported-not-destroyed"
  test "a value under a third key is left byte-identical and reported by resource and id" do
    under(@k3)
    lost = fixture("k-lost")
    before = stored(lost.id)

    under(@k2, @k1)
    assert {:ok, [outcome]} = Reencrypt.run(resources: [Fixture])
    assert outcome.unreadable == [{:api_key, lost.id}]
    assert outcome.rewritten == 0
    assert stored(lost.id) == before

    assert {:error, report} = Reencrypt.report(resources: [Fixture])
    assert report =~ "#{inspect(Fixture)}.api_key id=#{lost.id}"
    refute report =~ "k-lost"
  end

  @tag subject: "Lagrange.Resource.Secrets.Reencrypt/no-previous-key-no-run"
  test "without a previous key the rotation refuses, naming the variable" do
    under(@k2)
    assert {:error, message} = Reencrypt.run(resources: [Fixture])
    assert message =~ "LAGRANGE_SECRET_PREVIOUS_KEY"
  end
end
