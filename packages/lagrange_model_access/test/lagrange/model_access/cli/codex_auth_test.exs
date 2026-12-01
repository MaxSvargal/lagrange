defmodule Lagrange.ModelAccess.Cli.CodexAuthTest do
  use ExUnit.Case, async: true

  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.ModelAccess.Backend.Availability
  alias Lagrange.ModelAccess.Cli.CodexAuth
  alias Lagrange.ModelAccess.Cli.Launch
  alias Lagrange.ModelAccess.Cli.Redact
  alias Lagrange.ModelAccess.Cli.Stream

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp auth(at, token) do
    Jason.encode!(%{
      "auth_mode" => "chatgpt",
      "last_refresh" => DateTime.to_iso8601(at),
      "tokens" => %{
        "id_token" => "id-#{token}-0123456789",
        "access_token" => "access-#{token}-0123456789",
        "refresh_token" => "refresh-#{token}-0123456789",
        "account_id" => "account-0123456789"
      }
    })
  end

  defp ago(seconds), do: DateTime.add(DateTime.utc_now(), -seconds, :second)

  defp host!(dir, content) do
    host = Path.join(dir, "auth.json")
    File.write!(host, content)
    File.chmod!(host, 0o600)
    host
  end

  defp copy_path(dir, name) do
    path = Path.join([dir, name, ".codex", "auth.json"])
    File.mkdir_p!(Path.dirname(path))
    path
  end

  # The fake child: what codex does to its `auth.json` when it refreshes.
  defp refresh!(copy, at, token), do: File.write!(copy, auth(at, token))

  describe "model-access/FR-079 the sign-in file" do
    @tag scenario: "model-access/FR-079/S1"
    test "a refreshed sign-in is written back after the launch ends, either way", %{tmp_dir: dir} do
      host = host!(dir, auth(ago(3600), "old"))
      copy = copy_path(dir, "a")

      assert :done =
               CodexAuth.around(host, copy, File.read!(host), fn ->
                 refresh!(copy, ago(10), "new")
                 :done
               end)

      assert {:ok, content} = CodexAuth.read(host)

      assert content == File.read!(copy)

      assert {:ok, next} = CodexAuth.read(host)

      assert [_config, {".codex/auth.json", ^next}] =
               Lagrange.ModelAccess.Cli.Codex.home_files(codex_sign_in: next)

      assert next =~ "access-new"

      stale = host!(dir, auth(ago(9 * 86_400), "stale"))
      copy = copy_path(dir, "b")

      assert_raise RuntimeError, fn ->
        CodexAuth.around(stale, copy, File.read!(stale), fn ->
          refresh!(copy, ago(5), "after-crash")
          raise "the child died"
        end)
      end

      assert File.read!(stale) =~ "access-after-crash"
    end

    @tag scenario: "model-access/FR-079/S2"
    test "launches ending at once leave the latest refresh, written whole", %{tmp_dir: dir} do
      for round <- 1..10 do
        base = auth(ago(3600), "base")
        host = host!(dir, base)

        launches =
          for n <- 1..6 do
            copy = copy_path(dir, "r#{round}-#{n}")
            at = ago(600 - n * 60)
            parent = self()

            task =
              Task.async(fn ->
                send(parent, {:ready, n})

                CodexAuth.around(host, copy, base, fn ->
                  receive do
                    :go -> refresh!(copy, at, "r#{round}-#{n}")
                  end
                end)
              end)

            {task, auth(at, "r#{round}-#{n}")}
          end

        for n <- 1..6, do: assert_receive({:ready, ^n})
        for {task, _content} <- launches, do: send(task.pid, :go)
        Task.await_many(Enum.map(launches, &elem(&1, 0)))

        {_task, latest} = List.last(launches)
        assert File.read!(host) == latest, "round #{round}"
        assert Path.wildcard(host <> ".*.tmp") == []
      end
    end

    @tag scenario: "model-access/FR-079/S3"
    test "no sign-in on the host is :unauthenticated before anything starts", %{tmp_dir: dir} do
      assert %Availability{available?: false, reason: :unauthenticated} =
               CodexAuth.availability(fn _ -> nil end)

      missing = Path.join(dir, "absent.json")

      assert %Availability{available?: false, reason: :unauthenticated} =
               CodexAuth.availability(fn "CODEX_AUTH_FILE" -> missing end)

      with_env([{"CODEX_AUTH_FILE", missing}])
      storage = Path.join(dir, "storage")

      assert {:error, {:unavailable, %Availability{reason: :unauthenticated}}} =
               Stream.launch("hello", storage, nil, kind: :codex_cli, model: "gpt-6-sol")

      refute File.exists?(storage)
    end

    @tag scenario: "model-access/FR-079/S4"
    test "the sign-in is a private copy, outside argv and env", %{
      tmp_dir: dir
    } do
      content = auth(ago(60), "secret")
      tokens = for {_name, value} <- CodexAuth.secrets(content), do: value
      assert length(tokens) == 4

      storage = Path.join(dir, "storage")

      {args, env, files} =
        Stream.child("hello", storage, nil,
          kind: :codex_cli,
          model: "gpt-6-sol",
          env: [],
          codex_sign_in: content
        )

      carried = args ++ Enum.flat_map(env, fn {name, value} -> [name, value] end)
      for token <- tokens, value <- carried, do: refute(value =~ token)

      Launch.port_options("sh", [], storage_path: storage, home_files: files)
      copy = Path.join([Launch.agent_home(storage), ".codex", "auth.json"])

      assert File.read!(copy) == content
      assert Bitwise.band(File.stat!(copy).mode, 0o777) == 0o600

      line = "refused: " <> Enum.join(tokens, " ")
      redacted = Redact.redact(line, Redact.redactable_secrets(CodexAuth.secrets(content)))
      for token <- tokens, do: refute(redacted =~ token)
    end
  end
end
