defmodule Lagrange.ModelAccess.CredentialTest do
  @moduledoc """
  A model credential is encrypted at rest, unprintable, unique per
  `(tenant, provider)`, and reachable by its owning tenant alone.

  ## The two protections are tested separately because they fail separately

  `AshSandbox.EncryptedSecret` and `sensitive? true` guard different readers,
  and a resource carrying only one of them passes every test written for the
  other. So the ciphertext assertion reads the **raw column** through SQL,
  bypassing Ash entirely — the only vantage point from which the type's work is
  visible — and the redaction assertion inspects a **loaded struct**, which is
  where `sensitive?` does its work and where the type's ciphertext would look
  like a perfectly good secret if it were the only protection.

  ## Isolation carries more weight here than an ordinary policy test

  These rows sit in the **public schema** (see `Lagrange.ModelAccess`), so there is
  no schema boundary behind the policy. If the policy is wrong, one tenant reads
  — or rotates — another tenant's provider secret, and nothing else stops it.
  Same trade, and same reasoning, as `Lagrange.Metering.CrossTenantTest`.
  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [tenant_opts: 2]

  require Ash.Query

  alias Lagrange.ModelAccess
  alias Lagrange.ModelAccess.Credential
  alias Lagrange.Platform.TestSupport.Generators

  @sentinel "fake-key-sentinel-DO-NOT-LEAK-#{:erlang.phash2(:crypto.strong_rand_bytes(16))}"

  defp register(tenant_ref, opts \\ []) do
    ModelAccess.register_credential!(
      %{
        tenant_ref: tenant_ref,
        provider: Keyword.get(opts, :provider, "anthropic"),
        secret: Keyword.get(opts, :secret, @sentinel),
        funding_source: Keyword.get(opts, :funding_source, :tenant)
      },
      tenant_opts(tenant_ref, :normal_actor)
    )
  end

  setup do
    %{
      tenant_a: "tenant-a-#{System.unique_integer([:positive])}",
      tenant_b: "tenant-b-#{System.unique_integer([:positive])}"
    }
  end

  describe "🔒 the secret is encrypted at rest (FR-005) (015-FR-005)" do
    @tag subject: "Lagrange.ModelAccess/stored-column-holds-ciphertext-secret"
    test "the stored column holds ciphertext, not the secret", %{tenant_a: a} do
      credential = register(a)

      # Read the RAW column through SQL. Reading it back through Ash would
      # decrypt on the way out and show plaintext however the type behaves --
      # a test that queries through Ash passes against a plain `:string`
      # attribute, which is exactly the defect this guards.
      %{rows: [[stored]]} =
        Lagrange.Platform.TestRepo.query!(
          "select secret from model_credentials where id = $1",
          [Ecto.UUID.dump!(credential.id)]
        )

      refute stored == @sentinel,
             "the secret is stored in plaintext -- a database backup, a replica, " <>
               "or an operator with SELECT reads every tenant's provider key"

      refute String.contains?(stored, @sentinel)

      # Positively: it is the type's own format, not merely "something else".
      # Without this the assertion above passes against a column storing "".
      assert {:ok, raw} = Base.decode64(stored)

      assert byte_size(raw) > byte_size(@sentinel),
             "stored value is too short to be iv <> tag <> ciphertext"
    end

    @tag subject: "Lagrange.ModelAccess/round-trips-back-original-secret"
    test "it round-trips back to the original secret", %{tenant_a: a} do
      credential = register(a)

      reloaded = ModelAccess.get_credential!(credential.id, tenant_opts(a, :normal_actor))

      assert reloaded.secret == @sentinel,
             "the secret did not survive the encrypt/decrypt round trip -- a " <>
               "credential that cannot be read back is unusable, and the failure " <>
               "would surface as a provider auth error rather than as this"
    end

    @tag subject: "Lagrange.ModelAccess/two-credentials-same-secret-share"
    test "two credentials with the SAME secret do not share ciphertext", %{
      tenant_a: a,
      tenant_b: b
    } do
      # The fresh-IV-per-write property. Without it the scheme is deterministic
      # and leaks equality across rows: an operator sees which tenants share a
      # credential without decrypting anything.
      one = register(a)
      two = register(b)

      %{rows: [[stored_one], [stored_two]]} =
        Lagrange.Platform.TestRepo.query!(
          "select secret from model_credentials where id = any($1) order by id",
          [[Ecto.UUID.dump!(one.id), Ecto.UUID.dump!(two.id)] |> Enum.sort()]
        )

      refute stored_one == stored_two,
             "identical secrets produced identical ciphertext -- the encryption is " <>
               "deterministic and leaks equality between rows"
    end
  end

  describe "🔒 the secret is not printable (FR-005) (015-FR-005)" do
    @tag subject: "Lagrange.ModelAccess/inspecting-loaded-credential-reveal"
    test "inspecting a loaded credential does not reveal it", %{tenant_a: a} do
      credential = register(a)

      printed = inspect(ModelAccess.get_credential!(credential.id, tenant_opts(a, :normal_actor)))

      refute String.contains?(printed, @sentinel),
             "the secret appeared in inspect output. This is where credentials " <>
               "actually leak: a crashed changeset in a log, an {:error, changeset} " <>
               "in a test failure, a struct dumped by an observer"

      # ⚠️ MEASURED, not assumed. Ash **omits** a `sensitive?` attribute from
      # inspect output entirely -- there is no `**redacted**` marker on this
      # path, so an assertion looking for one fails against a CORRECT
      # implementation. The field name is absent along with its value:
      #
      #     %Credential{id: "...", tenant_ref: "t1", provider: "anthropic",
      #                 funding_source: :tenant, status: :active, ...}
      #
      # So the positive assertion is that `secret:` never appears as a key.
      # Checking only that the sentinel string is missing would pass against a
      # resource that prints `secret: "sk-something-else"`, which is still a
      # leak of every secret except the one this test happens to use.
      refute printed =~ ~r/\bsecret:/,
             "the `secret` key appeared in inspect output. Ash omits sensitive " <>
               "attributes entirely, so its presence means `sensitive? true` is " <>
               "not in force on this attribute"
    end

    @tag subject: "Lagrange.ModelAccess/error-failed-change-carry"
    test "an error from a failed change does not carry it", %{tenant_a: a} do
      register(a)

      # A duplicate registration fails on the identity. ⚠️ MEASURED: this path
      # does NOT carry the submitted attributes even without `sensitive?`, so on
      # its own this assertion is INERT -- it passes whether the protection is
      # present or absent (falsified directly: removing `sensitive? true` leaves
      # it green). It is kept because it pins the error path as safe, and paired
      # below with the changeset case, which is where the value really does
      # travel.
      {:error, error} =
        ModelAccess.register_credential(
          %{
            tenant_ref: a,
            provider: "anthropic",
            secret: @sentinel,
            funding_source: :tenant
          },
          tenant_opts(a, :normal_actor)
        )

      refute String.contains?(inspect(error), @sentinel)
      refute String.contains?(Exception.message(error), @sentinel)
    end

    @tag subject: "Lagrange.ModelAccess/changeset-flight-carry-secret-measured"
    test "⚠️ a CHANGESET in flight DOES carry the secret -- measured limit", %{tenant_a: a} do
      # ⚠️ This asserts a GAP, deliberately, the way `delegated_line_framing_test.exs`
      # asserts muontrap's truncation defect: the premise other claims rest on.
      #
      # MEASURED (ash, `changeset.ex:107-190`): the `Inspect` implementation for
      # `Ash.Changeset` redacts sensitive **arguments** -- that is the only
      # sensitivity-aware branch -- and prints `attributes:` verbatim with no
      # such check (line 184). `params` holds the raw submitted map regardless.
      #
      # So `AshSandbox.SandboxCredentialTemplate`'s claim that `sensitive? true`
      # "holds everywhere the value travels" is TOO STRONG, and no test anywhere
      # in this umbrella asserted otherwise before this one. It holds for loaded
      # structs and for error structs; it does NOT hold for a changeset dumped
      # mid-flight.
      #
      # Routing the secret through a `sensitive?` ARGUMENT does not fix it
      # either -- measured: the value must reach `attributes` to be stored, and
      # `attributes` is the unredacted branch.
      #
      # Consequence for `FR-005`, stated rather than papered over: a changeset
      # inspected in a log or a crash report leaks the secret. What keeps that
      # from happening is that nothing in this codebase inspects a credential
      # changeset -- which is a property of the call sites, not a mechanism.
      # If this ever stops failing, upstream fixed it and the warning below can
      # be retired.
      changeset =
        Ash.Changeset.for_create(
          Credential,
          :register,
          %{tenant_ref: a, provider: "anthropic", secret: @sentinel, funding_source: :tenant}
        )

      assert String.contains?(inspect(changeset), @sentinel),
             "an Ash changeset no longer prints sensitive attributes -- upstream " <>
               "has fixed this. Retire the FR-005 caveat in credential.ex and in " <>
               "sandbox_credential_template.ex's moduledoc"

      assert String.contains?(inspect(changeset.attributes), @sentinel)
    end
  end

  describe "🔒 one credential per tenant and provider (015-FR-005)" do
    @tag subject: "Lagrange.ModelAccess/duplicate-tenant-provider-rejected"
    test "a duplicate (tenant, provider) is rejected", %{tenant_a: a} do
      register(a)

      assert {:error, error} =
               ModelAccess.register_credential(
                 %{
                   tenant_ref: a,
                   provider: "anthropic",
                   secret: "sk-second",
                   funding_source: :tenant
                 },
                 tenant_opts(a, :normal_actor)
               )

      assert Exception.message(error) =~ ~r/already been taken|unique/i
    end

    @tag subject: "Lagrange.ModelAccess/same-provider-different-tenant-fine"
    test "the SAME provider for a DIFFERENT tenant is fine", %{tenant_a: a, tenant_b: b} do
      # Guards the identity being over-broad: keyed on `provider` alone it would
      # let the first tenant to register Anthropic lock out every other tenant.
      register(a)

      assert %Credential{} = register(b)
    end

    @tag subject: "Lagrange.ModelAccess/different-provider-same-tenant-fine"
    test "a DIFFERENT provider for the SAME tenant is fine", %{tenant_a: a} do
      register(a, provider: "anthropic")

      assert %Credential{} = register(a, provider: "openai")
    end
  end

  describe "🔒 rotation replaces the secret, never the row (FR-020 shape) (015-FR-005)" do
    @tag subject: "Lagrange.ModelAccess/rotating-keeps-id-identity"
    test "rotating keeps the id and the identity", %{tenant_a: a} do
      credential = register(a)

      rotated =
        ModelAccess.rotate_credential!(
          credential,
          %{secret: "sk-rotated"},
          tenant_opts(a, :normal_actor)
        )

      assert rotated.id == credential.id,
             "rotation created a new row -- the superseded secret is still in the " <>
               "table, and the identity would collide"

      assert rotated.secret == "sk-rotated"

      assert [_only_one] =
               Credential
               |> Ash.Query.filter(tenant_ref == ^a and provider == "anthropic")
               |> Ash.read!(tenant_opts(a, :normal_actor))
    end
  end

  describe "🔒 revoked and expired are distinguishable (T060) (015-FR-005)" do
    @tag subject: "Lagrange.ModelAccess/revoking-expiring-set-different-statuses"
    test "revoking and expiring set different statuses", %{tenant_a: a, tenant_b: b} do
      revoked = ModelAccess.revoke_credential!(register(a), tenant_opts(a, :normal_actor))
      expired = ModelAccess.expire_credential!(register(b), tenant_opts(b, :normal_actor))

      assert revoked.status == :revoked
      assert expired.status == :expired

      refute revoked.status == expired.status,
             "revoked and expired collapsed to one status -- T060 requires the " <>
               "cause be named, and the two have different remedies: a revoked " <>
               "credential needs a new one, an expired one may only need renewal"
    end
  end

  describe "🔒 a tenant reaches its own credential and no other (FR-006) (015-FR-005)" do
    @tag subject: "Lagrange.ModelAccess/tenant-scope-reads"
    test "a tenant scope reads only its own", %{tenant_a: a, tenant_b: b} do
      register(a)
      register(b)

      refs =
        ModelAccess.list_credentials!(tenant_opts(a, :normal_actor)) |> Enum.map(& &1.tenant_ref)

      assert refs == [a],
             "a tenant scope read a credential it does not own -- these rows share " <>
               "a schema with every other tenant's, so this policy is the ONLY " <>
               "thing separating them"

      refute b in refs
    end

    @tag subject: "Lagrange.ModelAccess/admin-path-crosses-tenants-deliberately"
    test "the admin path crosses tenants deliberately", %{tenant_a: a, tenant_b: b} do
      # Asserted so the scoped read above cannot pass merely because nothing is
      # readable at all -- the failure mode where a broken policy denies
      # everyone and every isolation test goes green.
      register(a)
      register(b)

      refs =
        ModelAccess.list_credentials!(actor: Generators.Accounts.platform_admin())
        |> Enum.map(& &1.tenant_ref)

      assert a in refs
      assert b in refs
    end

    @tag subject: "Lagrange.ModelAccess/tenant-b-rotate-tenant-credential"
    test "🔒 tenant B cannot ROTATE tenant A's credential", %{tenant_a: a, tenant_b: b} do
      # The write side of the isolation, and the one that matters most: a read
      # leak exposes a secret, but a rotation leak lets one tenant silently
      # break another tenant's model access -- and replace it with a value the
      # attacker knows.
      credential = register(a)

      assert {:error, %Ash.Error.Forbidden{}} =
               ModelAccess.rotate_credential(
                 credential,
                 %{secret: "sk-attacker-controlled"},
                 tenant_opts(b, :normal_actor)
               )

      assert ModelAccess.get_credential!(credential.id, tenant_opts(a, :normal_actor)).secret ==
               @sentinel
    end

    @tag subject: "Lagrange.ModelAccess/tenant-b-revoke-tenant-credential"
    test "🔒 tenant B cannot REVOKE tenant A's credential", %{tenant_a: a, tenant_b: b} do
      credential = register(a)

      assert {:error, %Ash.Error.Forbidden{}} =
               ModelAccess.revoke_credential(credential, tenant_opts(b, :normal_actor))

      assert ModelAccess.get_credential!(credential.id, tenant_opts(a, :normal_actor)).status ==
               :active
    end

    @tag subject: "Lagrange.ModelAccess/scope-tenant-reads-nothing"
    test "🔒 a scope with NO tenant reads nothing", %{tenant_a: a} do
      # The ambient-scope case. `context(:tenant_id)` is nil here, and an
      # `expr(tenant_ref == ^nil)` that matched anything would open every row to
      # any actor that simply omitted the context.
      register(a)

      assert ModelAccess.list_credentials!(actor: Generators.Accounts.normal_actor()) == []
    end
  end

  describe "funding_source records who supplied the credential (FR-024) (015-FR-005)" do
    @tag subject: "Lagrange.ModelAccess/both-members-accepted-stored"
    test "both members are accepted and stored", %{tenant_a: a, tenant_b: b} do
      assert register(a, funding_source: :tenant).funding_source == :tenant
      assert register(b, funding_source: :platform).funding_source == :platform
    end

    @tag subject: "Lagrange.ModelAccess/observed-side-atoms-accepted"
    test "🔒 the observed-side atoms are NOT accepted here", %{tenant_a: a} do
      # `Lagrange.ModelAccess.Cli.Events.funding_source/2` also returns `:harness_supplied`,
      # `:unfunded`, and `:unknown`. Those describe what funded a RUN, read back
      # from the harness; they cannot describe a credential this table holds --
      # there is no row for a credential the platform never supplied. Widening
      # this set to match the other would let "we don't know" be stored as a
      # funding source, which is what FR-024 exists to prevent.
      for observed <- [:harness_supplied, :unfunded, :unknown] do
        assert {:error, _} =
                 ModelAccess.register_credential(
                   %{
                     tenant_ref: a,
                     provider: "p-#{observed}",
                     secret: "sk-x",
                     funding_source: observed
                   },
                   tenant_opts(a, :normal_actor)
                 )
      end
    end
  end
end
