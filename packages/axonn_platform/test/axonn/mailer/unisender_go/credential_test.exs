defmodule Axonn.Mailer.UnisenderGo.CredentialTest do
  @moduledoc """
  The mail credential is read once at boot from an
  exported variable, and an unconfigured node ends up with no key rather than a
  key holding `nil`.

  ## Why `config/runtime.exs` is evaluated rather than read as text

  `Axonn.Design.Refero.CredentialTest` makes this argument first and it carries
  unchanged: a textual check could assert that the file mentions the variable,
  but not that an unconfigured node has no key -- which is the half everything
  downstream depends on, because `configured?/0` answers whether a key exists.

  ⚠️ `async: false`: this module mutates the OS environment of the whole VM.
  """
  # keep:needs-lib-seam -- swaps Axonn.Mailer.UnisenderGo.Credential, Axonn.Mailer
  use ExUnit.Case, async: false

  alias Axonn.Mailer.UnisenderGo.Credential

  @key_variable "UNISENDER_GO_API_KEY"
  @endpoint_variable "UNISENDER_GO_ENDPOINT"
  @default_endpoint "https://go2.unisender.ru/ru/transactional/api/v1"

  defp repo_root, do: Path.expand("../../../../../..", __DIR__)

  defp runtime_config(env) do
    previous = Map.new([@key_variable, @endpoint_variable], &{&1, System.get_env(&1)})

    try do
      Enum.each(env, fn
        {variable, nil} -> System.delete_env(variable)
        {variable, value} -> System.put_env(variable, value)
      end)

      Config.Reader.read!(Path.join(repo_root(), "config/runtime.exs"), env: :test, target: :host)
    after
      Enum.each(previous, fn
        {variable, nil} -> System.delete_env(variable)
        {variable, value} -> System.put_env(variable, value)
      end)
    end
  end

  describe "2.1 the credential is read at boot, in both directions" do
    test "🔒 exported variables become the configuration keys" do
      config =
        runtime_config(%{
          @key_variable => "a-key-from-the-environment",
          @endpoint_variable => "https://go1.unisender.ru/ru/transactional/api/v1"
        })

      assert get_in(config, [:axonn, Credential]) == [
               key: "a-key-from-the-environment",
               endpoint: "https://go1.unisender.ru/ru/transactional/api/v1"
             ]
    end

    test "🔒 an unexported key leaves no key at all" do
      config = runtime_config(%{@key_variable => nil, @endpoint_variable => nil})

      # ⚠️ Absent, not `nil`: `configured?/0` decides whether the adapter dials
      # (`accounts/FR-008`/S1), and a present empty key makes "no credential"
      # and "the provider refused ours" the same fact.
      refute Keyword.has_key?(Keyword.get(config, :axonn, []), Credential)
    end
  end

  describe "the seam answers a fact, not a shape" do
    setup do
      previous = Application.get_env(:axonn, Credential)

      on_exit(fn ->
        if previous,
          do: Application.put_env(:axonn, Credential, previous),
          else: Application.delete_env(:axonn, Credential)
      end)

      :ok
    end

    test "🔒 configured with a key, unconfigured without one" do
      Application.put_env(:axonn, Credential, key: "k")
      assert Credential.configured?()
      assert Credential.key() == {:ok, "k"}

      Application.delete_env(:axonn, Credential)
      refute Credential.configured?()
      assert Credential.key() == :error
    end

    test "🔒 a blank key is not a credential" do
      for blank <- ["", "   ", nil] do
        Application.put_env(:axonn, Credential, key: blank)
        refute Credential.configured?()
      end
    end

    test "🔒 the endpoint defaults to the owner's data centre and is overridable" do
      Application.delete_env(:axonn, Credential)
      assert Credential.endpoint() == @default_endpoint

      Application.put_env(:axonn, Credential, endpoint: "https://go1.unisender.example/v1/")
      assert Credential.endpoint() == "https://go1.unisender.example/v1"
    end

    test "🔒 redact/1 removes the key from a nested term and leaves other terms alone" do
      Application.put_env(:axonn, Credential, key: "super-secret")

      failure = %{
        reason: :timeout,
        request: %{headers: [{"x-api-key", "super-secret"}]}
      }

      redacted = Credential.redact(failure)

      refute redacted =~ "super-secret"
      assert redacted =~ "[REDACTED]"
      assert redacted =~ "timeout"
    end
  end

  # Tasks 4.1 and 4.2. Everything above asks what the credential *is*; these two
  # ask what a release does when it is missing, which is the failure `design.md`
  # records last and the suite could not otherwise see.
  #
  # ⚠️ `config/prod.exs` is read at `env: :prod` and evaluates no environment
  # variables at all, so it needs none of the scaffolding below.
  describe "4.1 the adapter is bound at compile time, in config/prod.exs" do
    test "🔒 prod binds the Unisender Go adapter" do
      config =
        Config.Reader.read!(Path.join(repo_root(), "config/prod.exs"),
          env: :prod,
          target: :host
        )

      assert get_in(config, [:axonn, Axonn.Mailer, :adapter]) == Axonn.Mailer.UnisenderGo

      # ⚠️ Load-bearing beside it: `Swoosh.ApiClient.post/4` does
      # `Application.fetch_env!(:swoosh, :api_client)` and raises on `false`, so
      # an environment with the adapter and no client sends nothing at all.
      assert get_in(config, [:swoosh, :api_client]) == Swoosh.ApiClient.Req
    end

    test "🔒 the runtime file does not bind an adapter, and says why" do
      # `config/2` in `config/runtime.exs` appends to an accumulator applied
      # after the file finishes; the presence check reads `Application.get_env`
      # while it is still running. A line there would look right and do nothing,
      # which is the mistake the raise's own text is written to head off.
      config = runtime_config(%{@key_variable => "k", @endpoint_variable => nil})

      refute config |> get_in([:axonn, Axonn.Mailer]) |> List.wrap() |> Keyword.has_key?(:adapter)
    end
  end

  # The `:prod` branch raises for ten other variables before it reaches the
  # mailer, so a test that wants to see the mailer check has to satisfy all of
  # them. Nothing here is a credential: every value is a placeholder chosen to
  # be obviously not one.
  @prod_environment %{
    "DATABASE_URL" => "ecto://axonn:axonn@localhost/axonn_not_a_real_database",
    "SANDBOX_CREDENTIAL_KEY" => String.duplicate("0", 44),
    "METERING_DEIDENTIFICATION_KEY" => String.duplicate("0", 44),
    "EXA_API_KEY" => "not-a-real-key",
    "UNSPLASH_ACCESS_KEY" => "not-a-real-key",
    "SECRET_KEY_BASE" => String.duplicate("0", 64),
    "PHX_HOST" => "axonn.test",
    # ⚠️ Mandatory: `runtime.exs` raises for it rather than defaulting, because
    # a shared default segments no tenant from any other while appearing to.
    "AXONN_SANDBOX_DB_USERNAME" => "axonn_tenant_admin",
    "AXONN_SANDBOX_DB_PASSWORD" => "not-a-real-password",
    "AXONN_TENANT_STORAGE_ROOT" => "/tmp/axonn-prod-config-test",
    "TOKEN_SIGNING_SECRET" => "not-a-real-secret",
    "IDENTITY_BASE_URL" => "https://axonn.test",
    "IDENTITY_FROM" => "Axonn <noreply@axonn.test>"
  }

  defp prod_runtime_config(overrides) do
    env = Map.merge(@prod_environment, overrides)
    previous = Map.new(Map.keys(env), &{&1, System.get_env(&1)})

    # The check fires only when the adapter is actually bound, and in this
    # environment it is bound to `Axonn.Mailer.CaptureAdapter`. `config/prod.exs`
    # is what binds it in a release; here the same fact is put in place directly
    # so that `runtime.exs` sees what a release would.
    mailer = Application.get_env(:axonn, Axonn.Mailer)

    try do
      Application.put_env(:axonn, Axonn.Mailer, adapter: Axonn.Mailer.UnisenderGo)

      Enum.each(env, fn
        {variable, nil} -> System.delete_env(variable)
        {variable, value} -> System.put_env(variable, value)
      end)

      Config.Reader.read!(Path.join(repo_root(), "config/runtime.exs"),
        env: :prod,
        target: :host
      )
    after
      Application.put_env(:axonn, Axonn.Mailer, mailer)

      Enum.each(previous, fn
        {variable, nil} -> System.delete_env(variable)
        {variable, value} -> System.put_env(variable, value)
      end)
    end
  end

  describe "4.2 a release with the adapter bound and no key refuses to boot" do
    test "🔒 an unset key raises rather than booting" do
      assert_raise RuntimeError, ~r/UNISENDER_GO_API_KEY\nis not set/, fn ->
        prod_runtime_config(%{@key_variable => nil})
      end
    end

    test "🔒 an exported-but-blank key raises too" do
      # The likelier of the two misconfigurations: the variable is in the unit
      # file with nothing after the `=`. `Credential.key/0` already treats blank
      # as absent, and a boot check that did not would let through exactly the
      # release this exists to stop.
      assert_raise RuntimeError, ~r/UNISENDER_GO_API_KEY/, fn ->
        prod_runtime_config(%{@key_variable => "   "})
      end
    end

    test "🔒 a key that is present boots, and is the one that was exported" do
      config = prod_runtime_config(%{@key_variable => "a-key-from-the-environment"})

      assert get_in(config, [:axonn, Credential, :key]) == "a-key-from-the-environment"
    end
  end
end
