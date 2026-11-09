defmodule Mix.Tasks.Host.EscrowInitTest do
  @moduledoc "`deployment/FR-149`: the task over real files, with real `age-keygen` and `sops`."
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    for tool <- ~w(age-keygen sops) do
      if System.find_executable(tool) == nil, do: flunk("#{tool} is what the escrow runs on")
    end

    root = Path.join(dir, "repo")
    File.mkdir_p!(Path.join(root, "ops"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))

    %{root: root, keys: Path.join(dir, "keys")}
  end

  defp init(root, argv) do
    Mix.Task.reenable("host.escrow_init")
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Host.EscrowInit.run(argv) end) end)
  end

  defp tree(dir) do
    for path <- Path.wildcard(Path.join(dir, "**"), match_dot: true), File.regular?(path) do
      {path, File.read!(path), File.stat!(path).mode}
    end
  end

  defp mode(path), do: Bitwise.band(File.stat!(path).mode, 0o777)

  describe "deployment/FR-149" do
    @tag subject: "deployment/FR-149/S1"
    test "S1: each key at 0600 opens what sops encrypts, leaving digests clear", ctx do
      init(ctx.root, ["--keys", ctx.keys])

      assert mode(ctx.keys) == 0o700
      secrets = Path.join(ctx.root, "ops/secrets")
      File.mkdir_p!(secrets)

      {cipher, 0} =
        System.cmd(
          "sh",
          [
            "-c",
            "printf 'secrets:\\n  K: placeholder-value\\ndigests:\\n  K: placeholder-digest\\n' | " <>
              "sops --encrypt --filename-override ops/secrets/platform.sops.yaml " <>
              "--input-type yaml --output-type yaml /dev/stdin"
          ],
          cd: ctx.root
        )

      file = Path.join(secrets, "platform.sops.yaml")
      File.write!(file, cipher)
      assert cipher =~ "K: placeholder-digest"
      refute cipher =~ "placeholder-value"

      for name <- ~w(operator recovery) do
        key = Path.join(ctx.keys, "#{name}.key")
        assert mode(key) == 0o600

        {plain, 0} = System.cmd("sops", ["--decrypt", file], env: [{"SOPS_AGE_KEY_FILE", key}])
        assert plain =~ "K: placeholder-value"
      end
    end

    @tag subject: "deployment/FR-149/S2"

    test "S2: an existing .sops.yaml stops it, naming the file, with nothing written", ctx do
      rule = Path.join(ctx.root, ".sops.yaml")
      File.write!(rule, "already here\n")

      assert_raise Mix.Error, ~r/\.sops\.yaml exists/, fn ->
        init(ctx.root, ["--keys", ctx.keys])
      end

      assert File.read!(rule) == "already here\n"
      refute File.exists?(ctx.keys)
    end

    @tag subject: "deployment/FR-149/S2"

    test "S2: either existing key stops it, naming the key, with nothing written", ctx do
      for name <- ~w(operator recovery) do
        File.rm_rf!(ctx.keys)
        File.mkdir_p!(ctx.keys)
        File.write!(Path.join(ctx.keys, "#{name}.key"), "placeholder\n")
        before = tree(ctx.keys)

        assert_raise Mix.Error, ~r/#{name}\.key exists/, fn ->
          init(ctx.root, ["--keys", ctx.keys])
        end

        assert tree(ctx.keys) == before
        refute File.exists?(Path.join(ctx.root, ".sops.yaml"))
      end
    end

    @tag subject: "deployment/FR-149/S2"

    test "S2: a directory inside the repository stops it, also through a link", ctx do
      link = Path.join(ctx.tmp_dir, "link")
      File.ln_s!(ctx.root, link)

      for dir <- [ctx.root, Path.join(ctx.root, "ops/age"), Path.join(link, "age/deeper")] do
        before = tree(ctx.root)

        assert_raise Mix.Error, ~r/inside the repository/, fn ->
          init(ctx.root, ["--keys", dir])
        end

        assert tree(ctx.root) == before
        refute File.exists?(Path.join(ctx.root, "ops/age"))
      end
    end

    @tag subject: "deployment/FR-149/S3"

    test "S3: the output holds the public keys, the paths and the instruction, never a private key",
         ctx do
      out = init(ctx.root, ["--keys", ctx.keys])

      for name <- ~w(operator recovery) do
        key = Path.join(ctx.keys, "#{name}.key")
        {public, 0} = System.cmd("age-keygen", ["-y", key])

        assert out =~ String.trim(public)
        assert out =~ key
        assert File.read!(Path.join(ctx.root, ".sops.yaml")) =~ String.trim(public)
        assert File.read!(key) =~ "AGE-SECRET-KEY"
      end

      assert out =~ "offline"
      refute out =~ "AGE-SECRET-KEY"
    end

    @tag subject: "deployment/FR-149/S3"

    test "S3: --json carries the same items, never a private key", ctx do
      out = init(ctx.root, ["--keys", ctx.keys, "--json"])
      items = out |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

      assert Enum.map(items, & &1["item"]) ==
               ~w(operator_key recovery_key sops_rule move_offline)

      refute out =~ "AGE-SECRET-KEY"
    end

    @tag subject: "deployment/FR-149/S3"

    test "S3: --dry-run runs nothing", ctx do
      out = init(ctx.root, ["--keys", ctx.keys, "--dry-run"])

      assert out =~ "age-keygen -o #{Path.join(ctx.keys, "operator.key")}"
      refute File.exists?(ctx.keys)
      refute File.exists?(Path.join(ctx.root, ".sops.yaml"))
    end
  end
end
