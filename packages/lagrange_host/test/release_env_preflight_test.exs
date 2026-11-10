defmodule LagrangeHost.ReleaseEnvPreflightTest do
  @moduledoc "`deployment/FR-198`: a check names what a converge would change in the release environment."
  use ExUnit.Case, async: true

  @moduletag :local_play

  alias LagrangeHost.CheckReport

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "platform")
  @filter Path.join(@role, "filter_plugins/release_env.py")
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @renames [
    %{old: "OLD_ONE", new: "NEW_ONE"},
    %{old: "OLD_TWO", new: "NEW_TWO"}
  ]

  defp filter(dir, function, fixture) do
    fixture_file = Path.join(dir, "fixture-#{function}.json")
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
        function = getattr(module, sys.argv[2])
        print(json.dumps(function(*json.load(open(sys.argv[3])))))
        """,
        @filter,
        function,
        fixture_file
      ],
      stderr_to_stdout: true
    )
  end

  defp differences(dir, rendered, current, secrets \\ %{}, renames \\ []) do
    assert {out, 0} =
             filter(dir, "lagrange_env_differences", [rendered, renames, current, secrets])

    JSON.decode!(out)
  end

  defp block do
    @role
    |> Path.join("tasks/release_env.yml")
    |> YamlElixir.read_from_file!()
    |> Enum.find(&is_list(&1["block"]))
  end

  defp check(dir, written, current, secrets) do
    File.write!(Path.join(dir, "env.j2"), written)
    File.write!(Path.join(dir, "product.env"), current)
    File.cp!(Path.join(@role, "templates/release.env.j2"), Path.join(dir, "release.env.j2"))

    play = [
      %{
        hosts: "localhost",
        gather_facts: false,
        ignore_errors: "{{ ansible_check_mode }}",
        vars: %{
          lagrange_product: "demo",
          lagrange_release_env_template: Path.join(dir, "env.j2"),
          lagrange_env_renames: @renames,
          lagrange_secret_values: secrets,
          lagrange_env_existing: %{}
        },
        tasks: [
          %{
            "ansible.builtin.slurp": %{src: Path.join(dir, "product.env")},
            register: "lagrange_env_current"
          },
          block(),
          %{"ansible.builtin.debug": %{msg: "past the release environment"}}
        ]
      }
    ]

    File.write!(Path.join(dir, "play.yml"), JSON.encode!(play))
    report = Path.join(dir, "report.jsonl")
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
          ["-c", "local", "--check", "play.yml"],
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_FILTER_PLUGINS", Path.join(@role, "filter_plugins")},
          {"ANSIBLE_CALLBACK_PLUGINS",
           Path.join(LagrangeHost.priv(), "ansible/callback_plugins")},
          {"ANSIBLE_CALLBACKS_ENABLED", "lagrange_check"},
          {"LAGRANGE_CHECK_REPORT", report}
        ]
      )

    {out, status, CheckReport.items(report)}
  end

  defp named(items, name), do: Enum.find(items, &(&1.item == name))

  describe "deployment/FR-198/S1" do
    @describetag scenario: "deployment/FR-198/S1"

    @tag subject: "deployment/FR-198/S1/the-filter-names-every-conflict"
    test "the converge's filter names every conflict at once and no value", %{tmp_dir: dir} do
      {out, status} =
        filter(dir, "lagrange_env_overlap", [
          "OTHER=1\n",
          @renames,
          "OLD_ONE=old-one\nNEW_ONE=new-one\nOLD_TWO=old-two\nNEW_TWO=new-two\n",
          "a"
        ])

      assert status != 0
      assert out =~ "NEW_ONE and OLD_ONE hold different values for NEW_ONE"
      assert out =~ "NEW_TWO and OLD_TWO hold different values for NEW_TWO"
      refute out =~ ~r/(old|new)-(one|two)/
    end

    @tag subject: "deployment/FR-198/S1/a-check-stops-on-them-and-writes-nothing"
    test "a check stops on them with the failure a converge gives", %{tmp_dir: dir} do
      held = "OLD_ONE=old-one\nNEW_ONE=new-one\nOLD_TWO=old-two\nNEW_TWO=new-two\n"

      {out, status, items} = check(dir, "OTHER=1\n", held, %{})

      assert status == 2
      assert out =~ "failed=1"
      refute out =~ "past the release environment"
      assert out =~ "NEW_ONE and OLD_ONE hold different values for NEW_ONE"
      assert out =~ "NEW_TWO and OLD_TWO hold different values for NEW_TWO"
      refute out =~ ~r/(old|new)-(one|two)/
      refute inspect(items) =~ ~r/(old|new)-(one|two)/
      assert named(items, "refused:").status == "fail"
      assert File.read!(Path.join(dir, "product.env")) == held
    end
  end

  describe "deployment/FR-198/S2" do
    @describetag scenario: "deployment/FR-198/S2"

    @tag subject: "deployment/FR-198/S2/each-name-and-what-decides-it"
    test "each differing name comes with what decides it", %{tmp_dir: dir} do
      rendered =
        "IN_FILE=file-value\nFOR_GENERATION=\nFROM_TEMPLATE=template-value\n" <>
          "THE_URL=ecto://app:file-value@db/app\nSAME=same-value\n"

      current =
        "IN_FILE=env-value\nFOR_GENERATION=env-value\nFROM_TEMPLATE=env-value\n" <>
          "THE_URL=ecto://app:env-value@db/app\nSAME=same-value\nGONE=env-value\n"

      rows =
        differences(dir, rendered, current, %{"IN_FILE" => "file-value", "FOR_GENERATION" => ""})

      assert rows == [
               %{"name" => "FOR_GENERATION", "wins" => "generated"},
               %{"name" => "FROM_TEMPLATE", "wins" => "template"},
               %{"name" => "GONE", "wins" => "dropped"},
               %{"name" => "IN_FILE", "wins" => "file"},
               %{"name" => "THE_URL", "wins" => "file"}
             ]
    end

    @tag subject: "deployment/FR-198/S2/a-check-names-them-through-the-role"
    test "a check through the role names them, warns and quotes no value", %{tmp_dir: dir} do
      {out, status, items} =
        check(
          dir,
          "IN_FILE=file-value\nFROM_TEMPLATE=template-value\nSAME=1\n",
          "IN_FILE=env-value\nFROM_TEMPLATE=env-value\nSAME=1\n",
          %{"IN_FILE" => "file-value"}
        )

      assert status == 0, out
      assert out =~ "past the release environment"
      assert %{status: "warn", detail: detail} = named(items, "env:IN_FILE")
      assert detail =~ "the secret file wins"
      assert %{status: "warn", detail: detail} = named(items, "env:FROM_TEMPLATE")
      assert detail =~ "the template wins"
      refute named(items, "env:SAME")
      refute inspect(items) =~ ~r/(file|template|env)-value/
      refute Enum.any?(items, &(&1.status == "fail"))
    end

    @tag subject: "deployment/FR-198/S2/a-conflict-row-names-who-holds-what"
    test "a conflict the differences list holds names its holders", %{tmp_dir: dir} do
      rows =
        differences(dir, "OTHER=1\n", "OLD_ONE=old-one\nNEW_ONE=new-one\n", %{}, [hd(@renames)])

      assert rows == [
               %{"name" => "NEW_ONE", "wins" => "conflict", "held" => ["NEW_ONE", "OLD_ONE"]}
             ]
    end
  end

  describe "deployment/FR-198/S3" do
    @describetag scenario: "deployment/FR-198/S3"

    @tag subject: "deployment/FR-198/S3/a-re-encoded-url-is-no-difference"
    test "a URL that decodes the same is no difference", %{tmp_dir: dir} do
      assert differences(
               dir,
               "THE_URL=ecto://app:p%40ss@db/app\n",
               "THE_URL=ecto://app:p%40ss@db/app\n"
             ) == []

      assert differences(
               dir,
               "THE_URL=ecto://app:p%40ss@db/app\n",
               "THE_URL=ecto://app:p@ss@db/app\n"
             ) == []
    end

    @tag subject: "deployment/FR-198/S3/a-carried-value-is-no-difference"
    test "a renamed value the converge carries over is no difference", %{tmp_dir: dir} do
      assert differences(dir, "OTHER=1\n", "OTHER=1\nOLD_ONE=held\nNEW_ONE=held\n", %{}, [
               hd(@renames)
             ]) ==
               []
    end
  end
end
