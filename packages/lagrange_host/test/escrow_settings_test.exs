defmodule LagrangeHost.EscrowSettingsTest do
  @moduledoc "`deployment/FR-148`: the real `escrow` role over a real file, with real `sops` and `age`."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @roles LagrangeHost.package_roles()

  setup %{tmp_dir: dir} do
    for tool <- ~w(age-keygen sops uvx) do
      if System.find_executable(tool) == nil, do: flunk("#{tool} is what the escrow runs on")
    end

    key = Path.join(dir, "age.key")
    {_, 0} = System.cmd("age-keygen", ["-o", key], stderr_to_stdout: true)
    {recipient, 0} = System.cmd("age-keygen", ["-y", key])

    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    File.mkdir_p!(Path.join(dir, "secrets"))
    File.write!(Path.join(dir, "secrets/SECRET_KEY_BASE"), "a-long-secret-for-the-escrow-test")

    File.write!(Path.join(repo, ".sops.yaml"), """
    creation_rules:
      - path_regex: ops/secrets/.*\\.sops\\.yaml$
        unencrypted_regex: ^digests$
        age: #{String.trim(recipient)}
    """)

    File.write!(Path.join(dir, "demo.env"), """
    OPERATOR_API_TOKEN=operator-token-value
    DEMO_REGION=en
    DEMO_ENDPOINT=https://settings.example/in
    DEMO_UNDECLARED=undeclared-value
    DEMO_DERIVED=derived-value
    DEMO_NOT_SET=
    """)

    %{key: key, repo: repo, escrow: Path.join(repo, "ops/secrets/platform.sops.yaml")}
  end

  defp playbook(dir) do
    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -v -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [{"ANSIBLE_NOCOLOR", "1"}, {"ANSIBLE_ROLES_PATH", @roles}]
    )
  end

  defp run_escrow(%{tmp_dir: dir, repo: repo}) do
    settings = ~w(DEMO_REGION DEMO_ENDPOINT DEMO_DERIVED DEMO_NOT_SET DEMO_ABSENT)

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      vars:
        ansible_python_interpreter: auto_silent
        lagrange_product: demo
        lagrange_repo_root: #{repo}
        lagrange_escrow_secrets_dir: #{dir}/secrets
        lagrange_escrow_env_file: #{dir}/demo.env
        lagrange_escrow_env_derived: [DEMO_DERIVED]
        lagrange_operator_settings: #{JSON.encode!(settings)}
      roles:
        - escrow
    """)

    playbook(dir)
  end

  defp capture(ctx) do
    assert {out, 0} = run_escrow(ctx)
    out
  end

  defp opened(%{key: key, escrow: escrow}) do
    {plain, 0} = System.cmd("sops", ["--decrypt", escrow], env: [{"SOPS_AGE_KEY_FILE", key}])
    YamlElixir.read_from_string!(plain)
  end

  describe "deployment/FR-148" do
    @tag subject: "deployment/FR-148/S1"
    test "S1: a declared setting is ciphertext in the file and the role prints no value", ctx do
      out = capture(ctx)
      file = YamlElixir.read_from_file!(ctx.escrow)

      assert Map.keys(file["secrets"]) |> Enum.sort() ==
               ~w(ENV.DEMO_ENDPOINT ENV.DEMO_REGION ENV.OPERATOR_API_TOKEN SECRET_KEY_BASE)

      assert Enum.all?(Map.values(file["secrets"]), &String.starts_with?(&1, "ENC["))
      assert Map.keys(file["digests"]) |> Enum.sort() == Map.keys(file["secrets"]) |> Enum.sort()

      refute File.read!(ctx.escrow) =~ "settings.example"
      refute out =~ "settings.example"
      refute out =~ "operator-token-value"

      assert opened(ctx)["secrets"]["ENV.DEMO_REGION"] == "en"
      assert opened(ctx)["secrets"]["ENV.DEMO_ENDPOINT"] == "https://settings.example/in"
    end

    @tag subject: "deployment/FR-148/S1"

    test "S1: a rule that leaves a value in clear fails and writes no file", ctx do
      rule = Path.join(ctx.repo, ".sops.yaml")
      File.write!(rule, String.replace(File.read!(rule), "^digests$", "^(digests|secrets)$"))

      assert {out, status} = run_escrow(ctx)
      assert status != 0
      refute File.exists?(ctx.escrow)
      refute out =~ "settings.example"
    end

    @tag subject: "deployment/FR-148/S1"
    test "S1: one secret of several that the file shows in clear fails the role", ctx do
      File.write!(Path.join(ctx.tmp_dir, "secrets/SECRET_KEY_BASE"), "OPERATOR_API_TOKEN")

      assert {out, status} = run_escrow(ctx)
      assert status != 0
      assert out =~ ~r/Read-back, no secret value appears in the file[^\n]*\n+fatal/
    end

    @tag subject: "deployment/FR-148/S1"

    test "S1: the seed of the environment on a restore returns the setting", ctx do
      capture(ctx)

      seed =
        Path.join(@roles, "accounts/tasks/restore.yml")
        |> YamlElixir.read_from_file!()
        |> Enum.find(&(&1["name"] =~ "seeded where the release environment does not exist"))
        |> Map.update!("ansible.builtin.copy", &Map.drop(&1, ~w(owner group)))

      File.write!(Path.join(ctx.tmp_dir, "seed.yml"), JSON.encode!([seed]))

      File.write!(Path.join(ctx.tmp_dir, "play.yml"), """
      - hosts: localhost
        gather_facts: false
        vars:
          lagrange_product: demo
          lagrange_restore_env_file: #{ctx.tmp_dir}/seeded.env
          lagrange_escrow: #{JSON.encode!(opened(ctx))}
          lagrange_escrow_names: "{{ lagrange_escrow.secrets.keys() | list }}"
        tasks:
          - ansible.builtin.import_tasks: seed.yml
      """)

      assert {_, 0} = playbook(ctx.tmp_dir)
      seeded = File.read!(Path.join(ctx.tmp_dir, "seeded.env"))
      assert seeded =~ "DEMO_REGION=en\n"
      assert seeded =~ "DEMO_ENDPOINT=https://settings.example/in\n"
    end

    @tag subject: "deployment/FR-148/S1"
    test "S1: a host that holds only settings captures them with no value to grep for", ctx do
      File.rm!(Path.join(ctx.tmp_dir, "secrets/SECRET_KEY_BASE"))
      File.write!(Path.join(ctx.tmp_dir, "demo.env"), "DEMO_REGION=en\n")

      out = capture(ctx)

      assert opened(ctx)["secrets"] == %{"ENV.DEMO_REGION" => "en"}
      assert out =~ ~r/Read-back, no secret value appears in the file[^\n]*\n+skipping/
    end

    @tag subject: "deployment/FR-148/S2"

    test "S2: an undeclared derived empty or absent name holds no key", ctx do
      capture(ctx)
      secrets = YamlElixir.read_from_file!(ctx.escrow)["secrets"]

      for name <- ~w(DEMO_UNDECLARED DEMO_DERIVED DEMO_NOT_SET DEMO_ABSENT) do
        refute Map.has_key?(secrets, "ENV.#{name}")
      end
    end
  end
end
