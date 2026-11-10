defmodule LagrangeHost.OldNamesTest do
  @moduledoc "`deployment/FR-099` and `deployment/FR-123`: the old inventory keys, and a variable's rename over one deploy."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @old_names Path.join(LagrangeHost.package_roles(), "base/tasks/old_names.yml")
  @filter Path.join(LagrangeHost.package_roles(), "platform/filter_plugins/release_env.py")
  @secrets_tasks Path.join(LagrangeHost.package_roles(), "accounts/tasks/secrets.yml")
  @healthchecks_tasks Path.join(LagrangeHost.package_roles(), "alerting/tasks/healthchecks.yml")

  defp ansible_core do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))
    version
  end

  defp play(dir, inventory_vars) do
    File.write!(Path.join(dir, "inventory.yml"), """
    all:
      hosts:
        localhost:
          ansible_connection: local
          #{Enum.map_join(inventory_vars, "\n      ", fn {k, v} -> "#{k}: #{v}" end)}
    """)

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      pre_tasks:
        - ansible.builtin.include_tasks: #{@old_names}
      tasks:
        - ansible.builtin.debug:
            msg: "product={{ lagrange_release_name }}"
    """)

    LagrangeHost.LocalPlay.cmd(
      [
        "--from",
        "ansible-core==#{ansible_core()}",
        "ansible-playbook",
        "-i",
        "inventory.yml",
        "play.yml"
      ],
      cd: dir,
      stderr_to_stdout: true,
      env: [{"ANSIBLE_NOCOLOR", "1"}, {"PYTHONDONTWRITEBYTECODE", "1"}]
    )
  end

  describe "deployment/FR-099/S1" do
    @describetag scenario: "deployment/FR-099/S1"

    @tag subject: "deployment/FR-099/S1"
    test "an inventory under the old names still converges, with one line naming the new ones",
         %{tmp_dir: dir} do
      {out, 0} = play(dir, axonn_release_name: "reelsberry")

      assert out =~ "product=reelsberry"
      assert [_] = Regex.scan(~r/axonn_release_name are read until 2026-12-31/, out)
      assert out =~ "set lagrange_release_name instead, or run mix lagrange.upgrade"
    end

    test "a new name in the inventory wins and nothing is named", %{tmp_dir: dir} do
      {out, 0} = play(dir, axonn_release_name: "old", lagrange_release_name: "new")

      assert out =~ "product=new"
      refute out =~ "are read until"
    end

    test "the generated playbook maps the old names before anything else", %{tmp_dir: root} do
      File.write!(
        Path.join(root, "ops/host.exs") |> tap(&File.mkdir_p!(Path.dirname(&1))),
        inspect(%{release: "demo"})
      )

      config = LagrangeHost.load(root)
      site = LagrangeHost.Playbook.derive(config, root, [])["site.yml"]

      [_, pre] = String.split(site, "pre_tasks:\n", parts: 2)

      assert pre =~
               ~r/\A\s+- name: The inventory's old variable names\n.*\n\s+name: base\n\s+tasks_from: old_names/
    end

    test "the generated playbook maps the old names on a run limited with --tags", %{
      tmp_dir: root
    } do
      File.mkdir_p!(Path.join(root, "ops"))
      File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))
      site = LagrangeHost.Playbook.derive(LagrangeHost.load(root), root, [])["site.yml"]
      [_, pre] = String.split(site, "  pre_tasks:\n", parts: 2)
      [old_names | _] = String.split(pre, ~r/(?=^    - name: )/m, trim: true)

      File.write!(Path.join(root, "inventory.yml"), """
      all:
        hosts:
          localhost:
            ansible_connection: local
            axonn_release_name: reelsberry
      """)

      File.write!(Path.join(root, "play.yml"), """
      - hosts: localhost
        gather_facts: false
        pre_tasks:
      #{old_names}  tasks:
          - ansible.builtin.debug:
              msg: "product={{ lagrange_release_name }}"
            tags: [x]
      """)

      {out, status} =
        LagrangeHost.LocalPlay.cmd(
          ~w(--from ansible-core==#{ansible_core()} ansible-playbook -i inventory.yml play.yml --tags x),
          cd: root,
          stderr_to_stdout: true,
          env: [
            {"ANSIBLE_NOCOLOR", "1"},
            {"PYTHONDONTWRITEBYTECODE", "1"},
            {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()}
          ]
        )

      assert status == 0, out
      assert out =~ "product=reelsberry"
    end
  end

  describe "deployment/FR-123/S2" do
    @describetag scenario: "deployment/FR-123/S2"

    @one_rename [%{old: "OLD_NAME", new: "LAGRANGE_NAME"}]
    @two_renames [
      %{old: "GENERIC_NAME", new: "LAGRANGE_NAME"},
      %{old: "DEMO_NAME", new: "LAGRANGE_NAME"}
    ]

    defp render(dir, written, renames \\ @one_rename) do
      assert {out, 0} = converge(dir, written, renames)
      assert out =~ "failed=0", out
      File.read!(Path.join(dir, "product.env"))
    end

    defp converge(dir, written, renames) do
      env_file = Path.join(dir, "product.env")
      File.write!(Path.join(dir, "env.j2"), written)

      File.write!(Path.join(dir, "play.yml"), """
      - hosts: localhost
        gather_facts: false
        vars:
          lagrange_env_current_release: #{dir}/current
          lagrange_release_env_template: #{dir}/env.j2
          lagrange_env_renames: #{JSON.encode!(renames)}
        tasks:
          - ansible.builtin.slurp:
              src: #{env_file}
            register: lagrange_env_current
            failed_when: false
          - ansible.builtin.include_role:
              name: platform
              tasks_from: env_release.yml
          - ansible.builtin.template:
              src: #{LagrangeHost.package_roles()}/platform/templates/release.env.j2
              dest: #{env_file}
      """)

      ansible_playbook(dir)
    end

    defp ansible_playbook(dir) do
      LagrangeHost.LocalPlay.cmd(
        [
          "--from",
          "ansible-core==#{ansible_core()}",
          "ansible-playbook",
          "-i",
          "localhost,",
          "-c",
          "local",
          "play.yml"
        ],
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()}
        ]
      )
    end

    defp overlap(dir, fixture) do
      fixture_file = Path.join(dir, "fixture.json")
      File.write!(fixture_file, JSON.encode!(fixture))

      System.cmd(
        "python3",
        [
          "-I",
          "-B",
          "-c",
          """
          import importlib.util, json, sys
          spec = importlib.util.spec_from_file_location("release_env", sys.argv[1])
          module = importlib.util.module_from_spec(spec)
          spec.loader.exec_module(module)
          fixture = json.load(open(sys.argv[2]))
          print(module.lagrange_env_overlap(fixture["rendered"], fixture["renames"], fixture["current"], fixture["release"]), end="")
          """,
          @filter,
          fixture_file
        ],
        stderr_to_stdout: true
      )
    end

    defp serve(dir, release) do
      link = Path.join(dir, "current")
      File.rm(link)
      File.mkdir_p!(Path.join(dir, release))
      File.ln_s!(Path.join(dir, release), link)
    end

    @tag subject: "deployment/FR-123/S2"
    test "the host holds both names until the serving release changes", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "product.env"), "OLD_NAME=value\nOTHER=1\n")
      serve(dir, "a")

      during = render(dir, "OTHER=1\n")
      assert during =~ ~r/^LAGRANGE_NAME=value$/m
      assert during =~ ~r/^OLD_NAME=value$/m

      assert render(dir, "OTHER=1\n") == during

      serve(dir, "b")
      after_deploy = render(dir, "OTHER=1\n")
      assert after_deploy == "OTHER=1\nLAGRANGE_NAME=value\n"

      assert render(dir, "OTHER=1\n") == after_deploy
    end

    @tag subject: "deployment/FR-123/S2/a-template-still-writing-the-old-name-mo"
    test "a template still writing the old name moves it to the new one", %{tmp_dir: dir} do
      serve(dir, "a")

      assert render(dir, "OLD_NAME=value\nOTHER=1\n") == "OTHER=1\nLAGRANGE_NAME=value\n"
    end

    @tag subject: "deployment/FR-123/S2/a-host-with-neither-name-gains-neither"
    test "a host with neither name gains neither", %{tmp_dir: dir} do
      serve(dir, "a")

      assert render(dir, "OTHER=1\n") == "OTHER=1\n"
    end

    @tag subject: "deployment/FR-123/S2/former-names-that-disagree-stop"
    test "former names that disagree stop the filter, naming both and no value", %{tmp_dir: dir} do
      {out, status} =
        overlap(dir, %{
          rendered: "OTHER=1\n",
          renames: @two_renames,
          current: "GENERIC_NAME=stale-value\nDEMO_NAME=live-value\n",
          release: "a"
        })

      assert status != 0
      assert out =~ "GENERIC_NAME"
      assert out =~ "DEMO_NAME"
      refute out =~ "stale-value"
      refute out =~ "live-value"
    end

    @tag subject: "deployment/FR-123/S2/former-names-that-agree-carry-over"
    test "former names that agree carry the one value", %{tmp_dir: dir} do
      assert {during, 0} =
               overlap(dir, %{
                 rendered: "OTHER=1\n",
                 renames: @two_renames,
                 current: "GENERIC_NAME=value\nDEMO_NAME=value\n",
                 release: "a"
               })

      assert during ==
               "OTHER=1\nLAGRANGE_NAME=value\nGENERIC_NAME=value\nDEMO_NAME=value\n# lagrange_env_overlap a\n"
    end

    @tag subject: "deployment/FR-123/S2/one-former-name-beside-an-empty-one"
    test "an empty former name holds nothing to disagree with", %{tmp_dir: dir} do
      assert {during, 0} =
               overlap(dir, %{
                 rendered: "OTHER=1\n",
                 renames: @two_renames,
                 current: "GENERIC_NAME=\nDEMO_NAME=value\n",
                 release: "a"
               })

      assert during == "OTHER=1\nLAGRANGE_NAME=value\nDEMO_NAME=value\n# lagrange_env_overlap a\n"
    end

    @tag subject: "deployment/FR-123/S2/a-new-name-a-former-name-disagrees-with"
    test "a new name a former name disagrees with stops too", %{tmp_dir: dir} do
      {out, status} =
        overlap(dir, %{
          rendered: "LAGRANGE_NAME=freshly-generated\n",
          renames: @one_rename,
          current: "OLD_NAME=the-key-in-use\n",
          release: "a"
        })

      assert status != 0
      assert out =~ "LAGRANGE_NAME"
      assert out =~ "OLD_NAME"
      refute out =~ "freshly-generated"
      refute out =~ "the-key-in-use"
    end

    @tag subject: "deployment/FR-123/S2/a-changed-value-under-one-name-is-no-con"
    test "a template changing the value of the one name it holds is no conflict", %{tmp_dir: dir} do
      assert {"LAGRANGE_NAME=new\n", 0} =
               overlap(dir, %{
                 rendered: "LAGRANGE_NAME=new\n",
                 renames: @one_rename,
                 current: "LAGRANGE_NAME=old\n",
                 release: "a"
               })
    end

    @tag subject: "deployment/FR-123/S2/the-converge-stops-and-writes-nothing"
    test "a converge over disagreeing former names stops and leaves the file", %{tmp_dir: dir} do
      serve(dir, "a")
      held = "GENERIC_NAME=stale-value\nDEMO_NAME=live-value\n"
      File.write!(Path.join(dir, "product.env"), held)

      {out, status} = converge(dir, "OTHER=1\n", @two_renames)

      assert status != 0
      assert out =~ "GENERIC_NAME"
      assert out =~ "DEMO_NAME"
      assert File.read!(Path.join(dir, "product.env")) == held
    end

    @tag subject: "deployment/FR-123/S2/the-role-shows-the-conflict-and-no-value"
    test "the role's censored write shows the conflict's names and no value", %{tmp_dir: dir} do
      serve(dir, "a")
      env_file = Path.join(dir, "etc/demo/demo.env")
      File.mkdir_p!(Path.dirname(env_file))
      File.write!(Path.join(dir, "env.j2"), "OTHER=1\n")
      held = "GENERIC_NAME=stale-value\nDEMO_NAME=live-value\n"
      File.write!(env_file, held)

      File.write!(Path.join(dir, "play.yml"), """
      - hosts: localhost
        gather_facts: false
        vars:
          lagrange_product: demo
          lagrange_secrets_dir: #{dir}/secrets
          lagrange_env_current_release: #{dir}/current
          lagrange_release_env_template: #{dir}/env.j2
          lagrange_env_renames: #{JSON.encode!(@two_renames)}
          lagrange_generated_env_secrets: []
          lagrange_env_existing: {}
        tasks:
          - ansible.builtin.slurp:
              src: #{env_file}
            register: lagrange_env_current
          - ansible.builtin.include_role:
              name: platform
              tasks_from: release_env.yml
      """)

      {out, status} = ansible_playbook(dir)

      assert status != 0
      assert out =~ ~r/GENERIC_NAME and DEMO_NAME hold different values/
      refute out =~ "stale-value"
      refute out =~ "live-value"
      refute out =~ "withheld"
      assert File.read!(env_file) == held
    end
  end

  describe "a generated secret over a rename" do
    @describetag scenario: "deployment/FR-123/S2"

    @one_rename [%{old: "OLD_SECRET", new: "NEW_SECRET"}]
    @two_renames [
      %{old: "GENERIC_SECRET", new: "NEW_SECRET"},
      %{old: "DEMO_SECRET", new: "NEW_SECRET"}
    ]

    defp secrets_converge(dir, secret_names, renames) do
      shims = Path.join(dir, "shims")
      File.mkdir_p!(shims)
      File.write!(Path.join(shims, "chown"), "#!/bin/sh\nexit 0\n")
      File.chmod!(Path.join(shims, "chown"), 0o755)

      tasks =
        @secrets_tasks
        |> YamlElixir.read_from_file!()
        |> Enum.reject(&(&1["ansible.builtin.file"] || &1["name"] =~ ~r/read once|Read-back/))

      File.write!(Path.join(dir, "tasks.yml"), JSON.encode!(tasks))

      generated =
        for name <- secret_names, do: %{name: name, gen: "printf regenerated", owner: "nobody"}

      File.write!(Path.join(dir, "play.yml"), """
      - hosts: localhost
        gather_facts: false
        vars:
          lagrange_secrets_dir: #{dir}/secrets
          lagrange_restore_env_file: #{dir}/absent.env
          lagrange_secret_rows: #{JSON.encode!(generated)}
          lagrange_env_renames: #{JSON.encode!(renames)}
        tasks:
          - ansible.builtin.include_tasks: tasks.yml
      """)

      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{ansible_core()} ansible-playbook -i localhost, -c local play.yml),
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"PATH", shims <> ":" <> System.get_env("PATH")}
        ]
      )
    end

    defp secret(dir, name), do: Path.join([dir, "secrets", name])

    defp hold(dir, name, value) do
      File.mkdir_p!(Path.join(dir, "secrets"))
      File.write!(secret(dir, name), value)
    end

    @tag subject: "deployment/FR-123/S2/a-renamed-secret-keeps-its-value"
    test "a secret under its former file name keeps its value and stays for a rollback", %{
      tmp_dir: dir
    } do
      hold(dir, "OLD_SECRET", "the-key-in-use")

      assert {out, 0} = secrets_converge(dir, ["NEW_SECRET"], @one_rename)

      assert out =~ "failed=0", out
      assert File.read!(secret(dir, "NEW_SECRET")) == "the-key-in-use"
      assert File.read!(secret(dir, "OLD_SECRET")) == "the-key-in-use"
      assert Bitwise.band(File.stat!(secret(dir, "NEW_SECRET")).mode, 0o777) == 0o600
    end

    @tag subject: "deployment/FR-123/S2/former-secret-files-that-disagree-stop"
    test "former secret files that disagree stop, naming both and generating nothing", %{
      tmp_dir: dir
    } do
      hold(dir, "GENERIC_SECRET", "stale-value")
      hold(dir, "DEMO_SECRET", "live-value")

      {out, status} = secrets_converge(dir, ["NEW_SECRET"], @two_renames)

      assert status != 0
      assert out =~ "GENERIC_SECRET and DEMO_SECRET hold different values for NEW_SECRET"
      refute out =~ "stale-value"
      refute out =~ "live-value"
      refute File.exists?(secret(dir, "NEW_SECRET"))
    end

    @tag subject: "deployment/FR-123/S2/a-secret-under-its-new-name-stays-put"
    test "a secret already under its new name is left as it is", %{tmp_dir: dir} do
      hold(dir, "NEW_SECRET", "current")
      hold(dir, "OLD_SECRET", "previous")

      assert {_out, 0} = secrets_converge(dir, ["NEW_SECRET"], @one_rename)

      assert File.read!(secret(dir, "NEW_SECRET")) == "current"
    end

    test "a secret no rename covers is generated once", %{tmp_dir: dir} do
      File.mkdir_p!(Path.join(dir, "secrets"))

      assert {_out, 0} = secrets_converge(dir, ["FRESH_SECRET"], @one_rename)
      assert File.read!(secret(dir, "FRESH_SECRET")) == "regenerated"

      File.write!(secret(dir, "FRESH_SECRET"), "kept")
      assert {_out, 0} = secrets_converge(dir, ["FRESH_SECRET"], @one_rename)
      assert File.read!(secret(dir, "FRESH_SECRET")) == "kept"
    end

    test "with no generated secrets a former file is left alone", %{tmp_dir: dir} do
      hold(dir, "OLD_SECRET", "the-key-in-use")

      assert {_out, 0} = secrets_converge(dir, [], @one_rename)

      assert File.ls!(Path.join(dir, "secrets")) == ["OLD_SECRET"]
      assert File.read!(secret(dir, "OLD_SECRET")) == "the-key-in-use"
    end
  end

  describe "the Healthchecks key" do
    @tag subject: "deployment/FR-123/S2/the-old-healthchecks-key-names-the-new"
    test "an escrow holding only the old key fails naming the new one", %{tmp_dir: dir} do
      tasks =
        @healthchecks_tasks
        |> YamlElixir.read_from_file!()
        |> Enum.reject(&Map.has_key?(&1, "community.sops.load_vars"))

      File.write!(Path.join(dir, "tasks.yml"), JSON.encode!(tasks))

      File.write!(Path.join(dir, "play.yml"), """
      - hosts: localhost
        gather_facts: false
        vars:
          lagrange_alert_escrow: ops/secrets/platform.sops.yaml
          lagrange_alert_escrow_values: {secrets: {OLD_KEY: held-value}}
          lagrange_alert_hc_api: http://127.0.0.1:9
          lagrange_alert_fixed_checks: [{signal: a, period: 60, grace: 60}]
          lagrange_alert_scheduled_units: []
        tasks:
          - ansible.builtin.include_tasks: tasks.yml
      """)

      {out, status} =
        LagrangeHost.LocalPlay.cmd(
          ~w(--from ansible-core==#{ansible_core()} ansible-playbook -i localhost, -c local play.yml),
          cd: dir,
          stderr_to_stdout: true,
          env: [{"ANSIBLE_NOCOLOR", "1"}, {"PYTHONDONTWRITEBYTECODE", "1"}]
        )

      assert status != 0
      assert out =~ "LAGRANGE_HEALTHCHECKS_API_KEY"
      refute out =~ "held-value"
    end
  end
end
