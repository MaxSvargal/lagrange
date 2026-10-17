defmodule Mix.Tasks.AxonnGen.UpgradeTest do
  # Sync: Igniter reads the project from the working directory, which the test changes
  use ExUnit.Case, async: false

  alias Mix.Tasks.AxonnGen.Upgrade

  @repo """
  defmodule Test.Repo do
    def installed_extensions, do: [AxonnKit.Extensions.Migration]
  end
  """

  @operation_test """
  defmodule TestWeb.CreateTaskTest do
    use ExUnit.Case

    test "probe" do
      AxonnKit.Probe.findings(:create_task)
      AxonnKit.Probe.Form.fields([])
      AxonnKit.Samples.text()
    end
  end
  """

  defp mix_exs(dep) do
    """
    defmodule Test.MixProject do
      use Mix.Project

      def project, do: [app: :test, version: "0.1.0", deps: deps()]

      defp deps do
        [
          {:jason, "~> 1.4"}#{dep}
        ]
      end
    end
    """
  end

  setup do
    root = Path.join(System.tmp_dir!(), "axonn-gen-upgrade-#{System.unique_integer([:positive])}")
    cwd = File.cwd!()
    File.mkdir_p!(root)

    on_exit(fn ->
      File.cd!(cwd)
      File.rm_rf!(root)
    end)

    %{root: root, cwd: cwd}
  end

  defp upgraded(root, files) do
    for {path, content} <- files do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), content)
    end

    File.cd!(root, fn ->
      igniter = Upgrade.from_kit(Igniter.new(), [])

      for source <- Rewrite.sources(igniter.rewrite),
          Rewrite.Source.updated?(source),
          into: %{},
          do: {Rewrite.Source.get(source, :path), Rewrite.Source.get(source, :content)}
    end)
  end

  test "every AxonnKit name becomes its AxonnApp or AxonnGen module", %{root: root} do
    changed =
      upgraded(root, %{
        "mix.exs" => mix_exs(~s(,\n      {:axonn_kit, path: "vendor/axonn_kit"})),
        "lib/test/repo.ex" => @repo,
        "test/test_web/create_task_test.exs" => @operation_test
      })

    assert changed["lib/test/repo.ex"] =~ "AxonnApp.Extensions.Migration"

    test_file = changed["test/test_web/create_task_test.exs"]
    assert test_file =~ "AxonnApp.Probe.findings(:create_task)"
    assert test_file =~ "AxonnApp.Probe.Form.fields([])"
    assert test_file =~ "AxonnGen.Samples.text()"
    refute test_file =~ "AxonnKit"

    refute changed["mix.exs"] =~ "axonn_kit"
    assert changed["mix.exs"] =~ ~s({:axonn_app, "~> 1.0", organization: "axonn"})
  end

  test "an application that names no AxonnKit module is left as it is", %{root: root} do
    assert upgraded(root, %{
             "mix.exs" => mix_exs(""),
             "lib/test/repo.ex" => "defmodule Test.Repo do\nend\n"
           }) == %{}
  end
end
