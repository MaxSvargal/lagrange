# protects: monitoring-console/FR-032 the console is served behind the host's proxy
defmodule LagrangeConsole.RuntimeConfigTest do
  use ExUnit.Case, async: false

  @runtime Path.expand("../../config/runtime.exs", __DIR__)

  @env %{
    "PHX_HOST" => "console.example.test",
    "PHX_PORT" => "8443",
    "PORT" => "4950",
    "SECRET_KEY_BASE" => String.duplicate("k", 64),
    "DATABASE_URL" => "ecto://u:p@localhost/console",
    "LAGRANGE_BASE_URL" => "https://console.example.test",
    "LAGRANGE_IDENTITY_FROM" => "console@example.test",
    "LAGRANGE_TOKEN_SIGNING_SECRET" => "test-token-signing-secret",
    "LAGRANGE_SECRET_KEY" => "test-secret-key",
    "LAGRANGE_DEIDENTIFICATION_KEY" => "test-deidentification-key",
    "LAGRANGE_STORAGE_ROOT" => "/tmp/console-storage",
    "SANDBOX_CREDENTIAL_KEY" => "test-sandbox-key"
  }

  setup do
    before = Map.new(@env, fn {name, _} -> {name, System.get_env(name)} end)
    System.put_env(@env)

    on_exit(fn ->
      Enum.each(before, fn
        {name, nil} -> System.delete_env(name)
        {name, value} -> System.put_env(name, value)
      end)
    end)
  end

  defp endpoint,
    do: Config.Reader.read!(@runtime, env: :prod)[:lagrange_console][LagrangeConsoleWeb.Endpoint]

  test "the release reads its public host and port and its listen port from the environment" do
    config = endpoint()

    assert config[:url] == [host: "console.example.test", port: 8443, scheme: "https"]
    assert config[:http] == [ip: {127, 0, 0, 1}, port: 4950]
  end

  test "with no public port set, the public port is 443" do
    System.delete_env("PHX_PORT")

    assert endpoint()[:url][:port] == 443
  end
end
