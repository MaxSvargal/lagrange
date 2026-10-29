defmodule Lagrange.Hosting.CredentialsTest do
  use ExUnit.Case, async: true

  # guards: unstated -- each published app signs sessions with a key of its own

  alias Lagrange.Hosting.Credentials
  alias Lagrange.Hosting.Credentials.Credential

  defp credential(database, secret) do
    %Credential{
      host: "localhost",
      host_from_sandbox: "host.docker.internal",
      port: 5432,
      database: database,
      role: database <> "_role",
      secret: secret
    }
  end

  describe "secret_key_base/1" do
    @tag subject: "Lagrange.Hosting.Credentials/long-enough-phoenix-same-every-restart"
    test "is long enough for Phoenix and the same on every restart" do
      key = Credentials.secret_key_base(credential("sandbox_a", "s3cret-a"))

      assert byte_size(key) >= 64
      assert key == Credentials.secret_key_base(credential("sandbox_a", "s3cret-a"))
    end

    @tag subject: "Lagrange.Hosting.Credentials/differs-between-sandboxes-so-app-s-session"
    test "differs between sandboxes, so one app's session cannot sign in to another" do
      a = Credentials.secret_key_base(credential("sandbox_a", "s3cret-a"))
      b = Credentials.secret_key_base(credential("sandbox_b", "s3cret-b"))

      refute a == b
      refute a =~ String.duplicate("a", 64)
    end
  end

  @tag subject: "Lagrange.Hosting.Credentials/installed-environment-carries-sandbox-s-own-key"
  @tag :tmp_dir
  test "the installed environment carries the sandbox's own key", %{tmp_dir: workspace} do
    credential = credential("sandbox_a", "s3cret-a")

    {:ok, path} = Credentials.install(workspace, credential)

    assert File.read!(path) =~
             "AXONN_SECRET_KEY_BASE=#{Credentials.secret_key_base(credential)}\n"
  end
end
