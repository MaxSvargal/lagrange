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

  @client_address ~S'''
  defmodule TestWeb.ClientAddress do
    @moduledoc """
    The address a request came from (`design/FR-336`): the connection's
    peer, or, when that peer is a trusted proxy, the last address of its
    `X-Forwarded-For`. Trusted proxies are
    `config :test, :trusted_proxies`, CIDR strings; unset, loopback and
    the private networks.
    """

    import Bitwise

    @private ~w(127.0.0.0/8 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 ::1/128 fc00::/7)

    def client(%Plug.Conn{remote_ip: peer} = conn) do
      with true <- Enum.any?(trusted(), &in_range?(peer, &1)),
           [_ | _] = forwarded <- forwarded(conn),
           {:ok, address} <- forwarded |> List.last() |> parse() do
        address
      else
        _peer_is_the_client -> peer
      end
    end

    defp in_range?(address, range) do
      {base, bits} =
        case String.split(range, "/", parts: 2) do
          [base, bits] -> {base, String.to_integer(bits)}
          [base] -> {base, nil}
        end

      with {:ok, base} <- parse(base),
           true <- tuple_size(base) == tuple_size(address) do
        width = tuple_size(address) * if(tuple_size(address) == 4, do: 8, else: 16)
        shift = width - (bits || width)
        bsr(to_integer(address), shift) == bsr(to_integer(base), shift)
      else
        _other -> false
      end
    end

    defp forwarded(conn) do
      conn
      |> Plug.Conn.get_req_header("x-forwarded-for")
      |> Enum.flat_map(&String.split(&1, ","))
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))
    end

    defp parse(text), do: text |> String.to_charlist() |> :inet.parse_strict_address()

    defp to_integer({a, b, c, d}), do: (a <<< 24) + (b <<< 16) + (c <<< 8) + d

    defp to_integer(address) when tuple_size(address) == 8,
      do: address |> Tuple.to_list() |> Enum.reduce(0, &((&2 <<< 16) + &1))

    defp trusted, do: Application.get_env(:test, :trusted_proxies, @private)
  end
  '''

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
    assert changed["mix.exs"] =~ ~s({:axonn_app, path: "vendor/axonn_app"})
  end

  test "an application that names no AxonnKit module is left as it is", %{root: root} do
    assert upgraded(root, %{
             "mix.exs" => mix_exs(""),
             "lib/test/repo.ex" => "defmodule Test.Repo do\nend\n"
           }) == %{}
  end

  test "a generated client address becomes one call to AxonnApp.RemoteIp", %{root: root} do
    changed = who_upgraded(root, %{"lib/test_web/client_address.ex" => @client_address})
    address = changed["lib/test_web/client_address.ex"]

    assert address =~ "defmodule TestWeb.ClientAddress do"
    assert address =~ "Application.get_env(:test, :trusted_proxies, AxonnApp.RemoteIp.private())"
    assert address =~ "AxonnApp.RemoteIp.client(conn, trusted)"
    refute address =~ "Bitwise"
  end

  test "an edited client address is left as it is", %{root: root} do
    edited = String.replace(@client_address, "10.0.0.0/8 ", "")
    assert who_upgraded(root, %{"lib/test_web/client_address.ex" => edited}) == %{}
  end

  test "generated scope helpers become AxonnApp.Who imports", %{root: root} do
    changed =
      who_upgraded(root, %{
        "lib/test_web/page_data.ex" => @page_data,
        "lib/test_web/records.ex" => @records
      })

    page_data = changed["lib/test_web/page_data.ex"]
    assert page_data =~ "import AxonnApp.Who, only: [as: 2, member: 1, user_id: 1]"

    assert page_data =~
             "deals: records(as(member(who), fn opts -> Test.Content.list_deals(opts) end))"

    refute page_data =~ ~r/defp (as|member|user_id)\(/
    assert {:ok, _quoted} = Code.string_to_quoted(page_data)

    records = changed["lib/test_web/records.ex"]
    assert records =~ "import AxonnApp.Who, only: [as: 2, person: 1]"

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

    assert page_data =~ "import AxonnApp.Who, only: [as: 2, member: 1]"
    assert page_data =~ "defp user_id(_who), do: :anonymous"
  end
end
