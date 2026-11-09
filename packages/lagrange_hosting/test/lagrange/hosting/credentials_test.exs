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
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "the installed environment carries the sandbox's own key", %{tmp_dir: workspace} do
    credential = credential("sandbox_a", "s3cret-a")

    {:ok, path} = Credentials.install(workspace, credential)

    assert File.read!(path) =~
             "LAGRANGE_SECRET_KEY_BASE=#{Credentials.secret_key_base(credential)}\n"
  end

  describe "a workspace written before the rename" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag scenario: "deployment/FR-121/S3"
    test "the file carries both names, and a source reading either reads the credential",
         %{tmp_dir: workspace} do
      {:ok, path} = Credentials.install(workspace, credential("sandbox_a", "s3cret-a"))
      written = File.read!(path)

      assert Path.basename(path) == ".lagrange-db.env"

      for {new, old} <- [
            {"LAGRANGE_DB_NAME", "AXONN_DB_NAME"},
            {"LAGRANGE_DB_PASSWORD", "AXONN_DB_PASSWORD"}
          ] do
        assert [_, value] = Regex.run(~r/^#{new}=(.+)$/m, written)
        assert written =~ "#{old}=#{value}\n"
      end

      runtime = Path.join(workspace, "config/runtime.exs")
      File.mkdir_p!(Path.dirname(runtime))

      for {source, reads?} <- [
            {~s|System.fetch_env!("LAGRANGE_DB_HOST")|, true},
            {~s|System.fetch_env!("AXONN_DB_HOST")|, true},
            {"import Config", false}
          ] do
        File.write!(runtime, source)
        assert Credentials.reads_credential?(workspace) == reads?
      end
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag scenario: "deployment/FR-121/S4"
    test "the old file is sourced alone, and the next write fills both", %{tmp_dir: workspace} do
      old = Path.join(workspace, ".axonn-db.env")
      File.write!(old, "AXONN_DB_NAME=from_old\n")

      run = fn script -> System.cmd("sh", ["-c", script <> "; echo \"$AXONN_DB_NAME\""]) end
      source = "set -a; #{Credentials.source_optional(workspace)}; set +a"

      assert {"from_old\n", 0} = run.(source)

      {:ok, _path} = Credentials.install(workspace, credential("sandbox_a", "s3cret-a"))

      assert File.read!(old) == File.read!(Path.join(workspace, Credentials.env_file()))
      assert File.stat!(old).mode |> Bitwise.band(0o777) == 0o600
      assert {"sandbox_a\n", 0} = run.(source)
    end

    test "a command that needs the credential still fails with neither file" do
      assert {output, status} =
               System.cmd("sh", ["-c", Credentials.with_env("echo ran", "/")],
                 stderr_to_stdout: true
               )

      assert status != 0
      refute output =~ ~r/^ran$/m
    end
  end
end
