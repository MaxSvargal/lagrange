defmodule Lagrange.Hosting.HostPlaybookTest do
  @moduledoc "`deployment/FR-095`: a product's host playbook is derived from its extensions."
  # Sync: cwd, app_env -- the task reads the product from the working directory and app env
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias LagrangeHost.Playbook

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @acme [
    Lagrange.ModelAccess.Extension,
    Lagrange.Storage.Extension,
    Lagrange.Billing.Extension,
    Lagrange.Hosting.Extension
  ]
  @without_hosting [
    Lagrange.ModelAccess.Extension,
    Lagrange.Storage.Extension,
    Lagrange.Billing.Extension
  ]
  @kernel ~w(accounts base toolchain access firewall confinement storage databases objects
             backups mail platform escrow drift alerting observe)
  @split %{
    "buildtools" => ~w(toolchain agent_cli media_programs),
    "runtime" => ~w(runtime sandbox_prewarm browser)
  }

  defp product(root, own, release \\ "demo") do
    put(root, "ops/host.exs", inspect(%{release: release}))
    if own, do: put(root, "ops/ansible/roles/roles.exs", inspect(%{roles: own}))
    LagrangeHost.load(root)
  end

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp plays(site_yml), do: site_yml |> YamlElixir.read_from_string!() |> Enum.map(&roles/1)

  defp roles(play) do
    for(entry <- play["roles"] || [], do: {entry["role"], entry["tags"] || []}) ++
      for task <- Enum.flat_map(play["tasks"] || [], &(&1["block"] || [&1])),
          role = task["ansible.builtin.import_role"] || task["ansible.builtin.include_role"],
          do: {role["name"], get_in(role, ["apply", "tags"]) || task["tags"] || []}
  end

  defp names(files), do: for(play <- plays(files["site.yml"]), do: Enum.map(play, &elem(&1, 0)))

  describe "deployment/FR-196/S1" do
    @describetag scenario: "deployment/FR-196/S1"

    @tag subject: "deployment/FR-196/S1"
    test "no product's playbook carries the retired registry role", %{tmp_dir: root} do
      config = product(root, nil)

      for registered <- [@acme, @without_hosting] do
        files = Playbook.derive(config, root, registered)
        refute files["site.yml"] =~ "registry"
      end
    end
  end

  describe "deployment/FR-095/S1" do
    @describetag scenario: "deployment/FR-095/S1"

    @tag subject: "deployment/FR-095/S1"
    test "acme's derived roles are today's site.yml roles, the kernel's in today's order",
         %{tmp_dir: root} do
      files = Playbook.derive(product(root, [{"runtime", ~w(runtime)}]), root, @acme)
      [host, tenant] = derived = names(files)
      extensions = ~w(agent_cli media_programs builder_storage sandbox_prewarm builder_platform
                      browser runtime)

      for play <- derived, do: assert(play == Enum.filter(@kernel, &(&1 in play)) ++ extensions)
      for role <- ~w(storage escrow alerting), do: assert(role in tenant and role not in host)

      today =
        Path.expand("../../fixtures/product_site.yml", __DIR__)
        |> File.read!()
        |> plays()
        |> Enum.concat()
        |> Enum.flat_map(fn {name, _tags} -> Map.get(@split, name, [name]) end)

      assert derived |> Enum.concat() |> Enum.uniq() |> Enum.sort() == Enum.sort(today)
      assert Enum.filter(today, &(&1 in @kernel)) == @kernel

      assert files["group_vars/all/extensions.yml"] =~
               "confinement: [sandbox_confinement]\n  databases: [sandbox_databases]\n"
    end
  end

  describe "deployment/FR-095/S2" do
    @describetag scenario: "deployment/FR-095/S2"

    @tag subject: "deployment/FR-095/S2"
    test "without hosting no sandbox role runs, and confinement does", %{tmp_dir: root} do
      files = Playbook.derive(product(root, nil), root, @without_hosting)
      derived = files |> names() |> Enum.concat()

      assert "confinement" in derived

      for role <-
            ~w(sandbox_confinement sandbox_databases gateway builder_storage builder_platform),
          do: refute(role in derived)

      assert files["group_vars/all/extensions.yml"] =~ "lagrange_role_parts: {}\n"

      confinement = Path.join(LagrangeHost.package_roles(), "confinement/tasks")
      refute File.exists?(Path.join(confinement, "build_slice.yml"))
      refute File.exists?(Path.join(confinement, "gateway.yml"))
      assert File.exists?(Path.join(confinement, "rootless_sandbox.yml"))
    end
  end

  describe "deployment/FR-098/S2" do
    @describetag scenario: "deployment/FR-098/S2"

    @tag subject: "deployment/FR-098/S2"
    test "only a product with hosting turns on hosting's checks", %{tmp_dir: root} do
      with_hosting =
        Playbook.derive(product(root, nil), root, @acme)["group_vars/all/extensions.yml"]

      without =
        Playbook.derive(product(root, nil), root, @without_hosting)[
          "group_vars/all/extensions.yml"
        ]

      for name <-
            ~w(lagrange_platform_capabilities lagrange_slot_ready_ask) do
        assert with_hosting =~ "\n#{name}: "
        refute without =~ name
      end

      assert {:ok, vars} = YamlElixir.read_from_string(with_hosting)

      defaults =
        YamlElixir.read_from_file!(
          Path.expand("../../../priv/ansible/roles/sandbox_databases/defaults/main.yml", __DIR__)
        )

      for name <- ~w(lagrange_pgb_socket_dir lagrange_pgb_port lagrange_provisioner_role) do
        assert vars[name] == defaults[name]
      end

      refute Map.has_key?(vars, "lagrange_release_env_required")
      assert vars["lagrange_slot_ready_ask"] == "/internal/tls/authorize?domain=readiness.invalid"
    end

    @tag subject: "deployment/FR-098/S2"
    test "a manifest that is not literal data is refused", %{tmp_dir: root} do
      put(root, "ops/ansible/roles/roles.exs", "%{roles: Enum.map([1], & &1)}")
      config = product(root, nil)

      assert_raise ArgumentError, ~r/not a literal/, fn ->
        Playbook.derive(config, root, @acme)
      end
    end
  end

  describe "deployment/FR-213/S3" do
    @describetag scenario: "deployment/FR-213/S3"

    @tag subject: "deployment/FR-213/S3"
    test "only a product with hosting has its gateway's descriptors counted", %{tmp_dir: root} do
      vars = fn registered ->
        Playbook.derive(product(root, nil), root, registered)["group_vars/all/extensions.yml"]
        |> YamlElixir.read_from_string!()
      end

      assert vars.(@acme)["lagrange_descriptor_units"] == ["ex-sandbox-gateway.service"]
      refute Map.has_key?(vars.(@without_hosting), "lagrange_descriptor_units")

      unit =
        Path.expand(
          "../../../priv/ansible/roles/sandbox_confinement/templates/ex-sandbox-gateway.service.j2",
          __DIR__
        )

      assert File.regular?(unit)
    end
  end

  describe "deployment/FR-219/S4" do
    @describetag scenario: "deployment/FR-219/S4"

    @tag subject: "deployment/FR-219/S4"
    test "only a product with hosting has its gateway in the status reader", %{tmp_dir: root} do
      vars = fn registered ->
        Playbook.derive(product(root, nil), root, registered)["group_vars/all/extensions.yml"]
        |> YamlElixir.read_from_string!()
      end

      assert vars.(@acme)["lagrange_gateway_unit"] == "ex-sandbox-gateway.service"
      refute Map.has_key?(vars.(@without_hosting), "lagrange_gateway_unit")
    end
  end

  describe "deployment/FR-095/S4" do
    @describetag scenario: "deployment/FR-095/S4"

    @tag subject: "deployment/FR-095/S4"
    test "the browser library's role runs after every extension role", %{tmp_dir: root} do
      for derived <- names(Playbook.derive(product(root, nil), root, @without_hosting)) do
        assert List.last(derived) == "browser"
        assert Enum.find_index(derived, &(&1 == "media_programs")) < length(derived) - 1
      end
    end
  end

  test "each package keeping roles keeps a molecule scenario of its own", %{tmp_dir: root} do
    config = product(root, nil)
    scenarios = LagrangeHost.Molecule.scenarios(config, root)

    for name <- ~w(default gateway model_access browser), do: assert(name in scenarios)

    for {name, package} <- [
          {"default", "lagrange_host"},
          {"gateway", "lagrange_hosting"},
          {"model_access", "lagrange_model_access"},
          {"browser", "lagrange_browser"}
        ] do
      {:ok, dir} = LagrangeHost.Molecule.scenario(config, root, name)
      assert Path.basename(Path.expand("../..", dir)) == package
    end
  end

  describe "deployment/FR-095/S5" do
    @describetag scenario: "deployment/FR-095/S5"

    @tag subject: "deployment/FR-095/S5"
    test "two derivations write the same bytes, and --check names a hand-edited site.yml",
         %{tmp_dir: root} do
      dir = Playbook.dir(product(root, nil), root)

      playbook = fn argv ->
        Mix.Task.reenable("lagrange.host.playbook")
        File.cd!(root, fn -> Mix.Tasks.Lagrange.Host.Playbook.run(argv) end)
      end

      playbook.([])
      first = File.read!(Path.join(dir, "site.yml"))
      playbook.([])
      assert File.read!(Path.join(dir, "site.yml")) == first

      File.write!(Path.join(dir, "site.yml"), first <> "# by hand\n")

      error =
        assert_raise Mix.Error, fn ->
          ExUnit.CaptureIO.capture_io(:stderr, fn -> playbook.(["--check"]) end)
        end

      assert error.message =~ "site.yml"
      refute error.message =~ "extensions.yml"
    end
  end

  defmodule Writer do
    @moduledoc false
    use Lagrange.Product, otp_app: :demo

    identity do
      name("Demo Shop")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Hosting.Extension)
    end
  end

  describe "deployment/FR-237/S1" do
    @describetag scenario: "deployment/FR-237/S1"

    @tag subject: "deployment/FR-237/S1"
    test "a release whose name is not the product's writes nothing, naming both", %{
      tmp_dir: root
    } do
      with_config(:lagrange_kernel, product: Writer)
      dir = Playbook.dir(product(root, nil, "demo"), root)

      playbook = fn ->
        Mix.Task.reenable("lagrange.host.playbook")
        File.cd!(root, fn -> Mix.Tasks.Lagrange.Host.Playbook.run([]) end)
      end

      error = assert_raise Mix.Error, playbook

      assert error.message ==
               "lagrange.host.playbook writes nothing: the release is demo and the product's " <>
                 "name is demoshop; lagrange_hosting writes runtime routes under the product's " <>
                 "name, which the host reads as the tenant's, so name the release demoshop in " <>
                 "ops/host.exs or the product demo"

      refute File.exists?(Path.join(dir, "site.yml"))

      product(root, nil, "demoshop")
      playbook.()
      assert File.exists?(Path.join(dir, "site.yml"))
    end
  end

  describe "deployment/FR-203/S6" do
    @describetag scenario: "deployment/FR-203/S6"

    defp after_reload(root, registered) do
      (Playbook.derive(product(root, nil), root, registered)["group_vars/all/extensions.yml"]
       |> YamlElixir.read_from_string!())["lagrange_caddy_after_reload"]
    end

    defp ask(root, command, env_line) do
      [["sh", "-c", script, "sh", "/etc/{{ lagrange_product }}/{{ lagrange_product }}.env" | _]] =
        command

      lib = Path.join(root, "lib")
      File.mkdir_p!(Path.join(lib, "bin"))
      eval = Path.join(lib, "bin/host-eval.sh")
      File.write!(eval, "#!/bin/sh\n{ echo \"$LAGRANGE_PRODUCT\"; cat; } >\"#{root}/asked\"\n")
      File.chmod!(eval, 0o755)
      env = Path.join(root, "acme.env")
      File.write!(env, "LAGRANGE_RELEASE_NAME=acme\n" <> env_line)
      File.rm(Path.join(root, "asked"))

      {_, 0} = System.cmd("sh", ["-c", script, "sh", env, "acme", lib])
      File.read(Path.join(root, "asked"))
    end

    @tag subject: "deployment/FR-203/S6"
    test "a product with hosting asks its reconciler for a pass after each reload",
         %{tmp_dir: root} do
      command = after_reload(root, @acme)

      assert [[_, _, _, _, _, "{{ lagrange_product }}", "{{ lagrange_deploy_lib }}"]] = command

      assert ask(root, command, "LAGRANGE_CADDY_RECONCILER=1\n") ==
               {:ok, "acme\nLagrange.Hosting.Routing.CaddyReconciler.request()\n"}

      assert {:ok, _} = ask(root, command, "")
      assert ask(root, command, "LAGRANGE_CADDY_RECONCILER=0\n") == {:error, :enoent}
      assert ask(root, command, "LAGRANGE_CADDY_RECONCILER=false\n") == {:error, :enoent}

      refute Map.has_key?(
               Playbook.derive(product(root, nil), root, @without_hosting)[
                 "group_vars/all/extensions.yml"
               ]
               |> YamlElixir.read_from_string!(),
               "lagrange_caddy_after_reload"
             )
    end

    test "the host installs the script the command runs" do
      defaults =
        Path.join(LagrangeHost.package_roles(), "accounts/defaults/main.yml")
        |> File.read!()
        |> YamlElixir.read_from_string!()

      assert "host-eval.sh" in defaults["lagrange_deploy_scripts"]
    end
  end
end
