defmodule Mix.Tasks.LagrangeGen.UpgradeTest do
  # Sync: node_cwd -- Igniter reads the project from the working directory, which the test changes
  use ExUnit.Case, async: false
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Mix.Tasks.LagrangeGen.Upgrade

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

  @client_address File.read!(Path.expand("../../fixtures/client_address_1_1.txt", __DIR__))

  @page_data """
  defmodule TestWeb.PageData do
    @moduledoc "The assigns every page renders from."

    def load(page, who) do
      %{
        page: page,
        deals: as(member(who), fn opts -> Test.Content.list_deals(opts) end),
        notes: records(fn query -> Test.Content.list_notes_for_person(who.visitor_id, user_id(who), query) end)
      }
    end

    defp records(read), do: read.(query: [])

    defp as(nil, _read), do: []
    defp as(scope, read), do: records(&read.(&1 ++ scope))

    defp member(%{user: %{} = user, organization_id: organization}) when is_binary(organization),
      do: [actor: user, tenant: organization]

    defp member(_who), do: nil

    defp user_id(%{user: %{id: id}}), do: id
    defp user_id(_who), do: nil
  end
  """

  @records """
  defmodule TestWeb.Records do
    @moduledoc "Each record page's assigns."

    def deal(id, who) do
      [record] =
        as(
          person(who),
          fn opts -> Test.Content.list_deals(opts) end,
          id: id
        )

      record
    end

    defp records(read, filter), do: read.(query: [filter: filter])

    defp as(nil, _read, _filter), do: []
    defp as(scope, read, filter), do: records(&read.(&1 ++ scope), filter)

    defp person(%{user: %{} = user}), do: [actor: user]
    defp person(_who), do: nil
  end
  """

  defp who_upgraded(root, files),
    do: upgraded(root, Map.put(files, "mix.exs", mix_exs("")), &Upgrade.to_runtime_helpers/2)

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

  setup %{tmp_dir: root} do
    cwd = File.cwd!()

    on_exit(fn ->
      File.cd!(cwd)
    end)

    %{root: root, cwd: cwd}
  end

  defp upgraded(root, files, step \\ &Upgrade.from_kit/2) do
    for {path, content} <- files do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), content)
    end

    File.cd!(root, fn ->
      igniter = step.(Igniter.new(), [])

      for source <- Rewrite.sources(igniter.rewrite),
          Rewrite.Source.updated?(source),
          into: %{},
          do: {Rewrite.Source.get(source, :path), Rewrite.Source.get(source, :content)}
    end)
  end

  test "every AxonnKit name becomes its LagrangeApp or LagrangeGen module", %{root: root} do
    changed =
      upgraded(root, %{
        "mix.exs" => mix_exs(~s(,\n      {:axonn_kit, path: "vendor/axonn_kit"})),
        "lib/test/repo.ex" => @repo,
        "test/test_web/create_task_test.exs" => @operation_test
      })

    assert changed["lib/test/repo.ex"] =~ "LagrangeApp.Extensions.Migration"

    test_file = changed["test/test_web/create_task_test.exs"]
    assert test_file =~ "LagrangeApp.Probe.findings(:create_task)"
    assert test_file =~ "LagrangeApp.Probe.Form.fields([])"
    assert test_file =~ "LagrangeGen.Samples.text()"
    refute test_file =~ "AxonnKit"

    refute changed["mix.exs"] =~ "axonn_kit"
    assert changed["mix.exs"] =~ ~s({:lagrange_app, path: "vendor/lagrange_app"})
  end

  test "an application that names no AxonnKit module is left as it is", %{root: root} do
    assert upgraded(root, %{
             "mix.exs" => mix_exs(""),
             "lib/test/repo.ex" => "defmodule Test.Repo do\nend\n"
           }) == %{}
  end

  test "a generated client address becomes one call to LagrangeApp.RemoteIp", %{root: root} do
    changed = who_upgraded(root, %{"lib/test_web/client_address.ex" => @client_address})
    address = changed["lib/test_web/client_address.ex"]

    assert address =~ "defmodule TestWeb.ClientAddress do"

    assert address =~
             "Application.get_env(:test, :trusted_proxies, LagrangeApp.RemoteIp.private())"

    assert address =~ "LagrangeApp.RemoteIp.client(conn, trusted)"
    refute address =~ "Bitwise"
  end

  test "an edited client address is left as it is", %{root: root} do
    edited = String.replace(@client_address, "10.0.0.0/8 ", "")
    assert who_upgraded(root, %{"lib/test_web/client_address.ex" => edited}) == %{}
  end

  test "generated scope helpers become LagrangeApp.Who imports", %{root: root} do
    changed =
      who_upgraded(root, %{
        "lib/test_web/page_data.ex" => @page_data,
        "lib/test_web/records.ex" => @records
      })

    page_data = changed["lib/test_web/page_data.ex"]
    assert page_data =~ "import LagrangeApp.Who, only: [as: 2, member: 1, user_id: 1]"

    assert page_data =~
             "deals: records(as(member(who), fn opts -> Test.Content.list_deals(opts) end))"

    refute page_data =~ ~r/defp (as|member|user_id)\(/
    assert {:ok, _quoted} = Code.string_to_quoted(page_data)

    records = changed["lib/test_web/records.ex"]
    assert records =~ "import LagrangeApp.Who, only: [as: 2, person: 1]"

    assert records =~
             ~r/records\(as\(person\(who\), fn opts -> Test.Content.list_deals\(opts\) end\),\s+id: id/

    refute records =~ ~r/defp (as|person)\(/
  end

  test "an edited helper stays, and nothing else is imported for it", %{root: root} do
    edited =
      String.replace(
        @page_data,
        "defp user_id(_who), do: nil",
        "defp user_id(_who), do: :anonymous"
      )

    page_data =
      who_upgraded(root, %{"lib/test_web/page_data.ex" => edited})["lib/test_web/page_data.ex"]

    assert page_data =~ "import LagrangeApp.Who, only: [as: 2, member: 1]"
    assert page_data =~ "defp user_id(_who), do: :anonymous"
  end

  defp endpoint(plug),
    do: """
    defmodule TestWeb.Endpoint do
      if code_reloading? do
        plug Phoenix.LiveReloader
        #{plug}
      end
    end
    """

  @dev "import Config\n\n\nconfig :test, TestWeb.Endpoint,\n  code_reloader: true,\n  debug_errors: true\n"

  defp reloader_upgraded(root, files),
    do: upgraded(root, Map.put(files, "mix.exs", mix_exs("")), &Upgrade.to_last_good_build/2)

  test "the dev endpoint keeps the last good build and shows no debug page", %{root: root} do
    changed =
      reloader_upgraded(root, %{
        "lib/test_web/endpoint.ex" => endpoint("plug Phoenix.CodeReloader"),
        "config/dev.exs" => @dev
      })

    assert changed["lib/test_web/endpoint.ex"] ==
             endpoint("plug Phoenix.CodeReloader, reloader: &LagrangeApp.LastGoodBuild.reload/2")

    assert changed["config/dev.exs"] ==
             String.replace(@dev, "debug_errors: true", "debug_errors: false")
  end

  test "an edited code reloader plug and dev config are left as they are", %{root: root} do
    assert reloader_upgraded(root, %{
             "lib/test_web/endpoint.ex" =>
               endpoint("plug Phoenix.CodeReloader, reloader: &TestWeb.Reload.reload/2"),
             "config/dev.exs" => String.replace(@dev, "true\n", "false\n")
           }) == %{}
  end
end
