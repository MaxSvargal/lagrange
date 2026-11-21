defmodule Lagrange.Hosting.RehearsalRewriteTest do
  @moduledoc "Hosting's credentials are re-encrypted in the rehearsal export (`platform/FR-229`)."
  # Sync: app_env -- the credential key is app env.
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Platform.Release.RehearsalExport

  @table "rehearsal_credentials"
  @production Base.encode64(String.duplicate("p", 32))
  @rehearsal Base.encode64(String.duplicate("r", 32))
  @target %{table: @table, schema: nil, pk: "id", columns: ["secret"]}

  defp key(encoded) do
    Application.put_env(:ash_sandbox, AshSandbox.EncryptedSecret, key: encoded)
  end

  setup do
    previous = Application.get_env(:ash_sandbox, AshSandbox.EncryptedSecret)

    on_exit(fn ->
      if previous,
        do: Application.put_env(:ash_sandbox, AshSandbox.EncryptedSecret, previous),
        else: Application.delete_env(:ash_sandbox, AshSandbox.EncryptedSecret)
    end)

    key(@production)
    {:ok, stored} = AshSandbox.EncryptedSecret.dump_to_native("production-password", [])

    Ecto.Adapters.SQL.query!(
      Repo,
      "CREATE TABLE #{@table} (id serial PRIMARY KEY, secret text)",
      []
    )

    Ecto.Adapters.SQL.query!(Repo, "INSERT INTO #{@table} (secret) VALUES ($1)", [stored])
    :ok
  end

  defp export(rewrites) do
    key(@rehearsal)

    {:ok, _} =
      RehearsalExport.sanitize(
        repo: Repo,
        tables: [],
        kept: MapSet.new(),
        rewrites: rewrites,
        targets: [@target]
      )

    %{rows: [[stored]]} = Ecto.Adapters.SQL.query!(Repo, "SELECT secret FROM #{@table}", [])
    stored
  end

  @tag scenario: "platform/FR-229/S1"
  @tag subject: "platform/FR-229/S1/hostings-credentials-are-re-encrypted"
  test "the exported credential opens under the rehearsal key and not the production key" do
    stored = export(Lagrange.Hosting.Extension.rehearsal_rewrites())

    assert {:ok, "rehearsal-placeholder"} = AshSandbox.EncryptedSecret.cast_stored(stored, [])
    key(@production)
    assert :error = AshSandbox.EncryptedSecret.cast_stored(stored, [])
  end

  test "hosting declares the rewrite by name" do
    assert [{"reencrypt_credentials", _}] = Lagrange.Hosting.Extension.rehearsal_rewrites()
  end
end
