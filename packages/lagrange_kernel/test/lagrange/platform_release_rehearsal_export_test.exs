defmodule Lagrange.Platform.Release.RehearsalExportTest do
  @moduledoc """
  The rehearsal export carries no content and no secret (`platform/FR-229`).
  """

  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.Release.RehearsalExport

  @table "rehearsal_probe"
  @salt "fixed-salt-for-the-test"

  setup do
    Ecto.Adapters.SQL.query!(
      Repo,
      "CREATE TABLE #{@table} (id serial PRIMARY KEY, email text UNIQUE, note text, kind text, " <>
        "tags text[], doc jsonb, qty integer)",
      []
    )

    Ecto.Adapters.SQL.query!(
      Repo,
      "INSERT INTO #{@table} (email, note, kind, tags, doc, qty) VALUES " <>
        "('ada@example.com', 'n1', 'briefer', ARRAY['a', 'b'], " <>
        ~s|'{"prompt": "do the thing", "n": 3, "list": ["x", 2]}', 7)|,
      []
    )

    :ok
  end

  defp row do
    Repo
    |> Ecto.Adapters.SQL.query!("SELECT email, note, kind, tags, doc, qty FROM #{@table}", [])
    |> Map.fetch!(:rows)
    |> hd()
  end

  describe "sanitize/1" do
    @tag subject: "platform/FR-229/export-replaces-string-attributes-with-placeholders"
    test "a string attribute leaves the export as a placeholder" do
      kept = MapSet.new([{@table, "kind"}])

      assert {:ok, %{@table => rewritten}} =
               RehearsalExport.sanitize(tables: [@table], kept: kept, salt: @salt, rewrites: [])

      assert Enum.sort(rewritten) == ~w(doc email note tags)

      [email, note, kind, tags, doc, qty] = row()
      assert email =~ ~r/\Ar-[0-9a-f]{64}\z/
      assert note =~ ~r/\Ar-[0-9a-f]{64}\z/
      assert Enum.all?(tags, &(&1 =~ ~r/\Ar-/))
      assert kind == "briefer"
      assert qty == 7
      assert doc["prompt"] =~ ~r/\Ar-/
      assert doc["n"] == 3
      assert [<<"r-", _::binary>>, 2] = doc["list"]
    end

    @tag subject: "platform/FR-229/export-placeholders-keep-unique-indexes"
    test "equal values stay equal so unique indexes hold, and the salt decides the placeholder" do
      Ecto.Adapters.SQL.query!(
        Repo,
        "INSERT INTO #{@table} (email) VALUES ('grace@example.com')",
        []
      )

      assert {:ok, _} =
               RehearsalExport.sanitize(
                 tables: [@table],
                 kept: MapSet.new(),
                 salt: @salt,
                 rewrites: []
               )

      emails =
        Repo |> Ecto.Adapters.SQL.query!("SELECT email FROM #{@table}", []) |> Map.fetch!(:rows)

      assert length(Enum.uniq(emails)) == 2
    end
  end

  describe "scan/1" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    @tag subject: "platform/FR-229/export-scan-refuses-a-host-secret"
    test "a value planted from a fixture secrets directory refuses the export naming table and column",
         %{tmp_dir: dir} do
      secrets = Path.join(dir, "secrets")
      File.mkdir_p!(secrets)
      File.write!(Path.join(secrets, "db"), "s3cr3t-value-12345\n")
      env = Path.join(dir, "product.env")
      File.write!(env, "SECRET_KEY_BASE=another-planted-value\nPORT=4000\n")

      opts = [tables: [@table], secrets_dir: secrets, env_file: env]
      assert :ok = RehearsalExport.scan(opts)

      Ecto.Adapters.SQL.query!(Repo, "UPDATE #{@table} SET note = 'x s3cr3t-value-12345 x'", [])

      assert {:error, message} = RehearsalExport.scan(opts)
      assert message =~ "#{@table}.note"
      refute message =~ "s3cr3t-value-12345"

      Ecto.Adapters.SQL.query!(
        Repo,
        "UPDATE #{@table} SET note = 'n', kind = 'another-planted-value'",
        []
      )

      assert {:error, message} = RehearsalExport.scan(opts)
      assert message =~ "#{@table}.kind"
    end
  end
end
