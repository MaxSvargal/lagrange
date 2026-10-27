defmodule Axonn.SourceRulesTest do
  @moduledoc "Axonn's source rules (`Ops.Gates.SourceRules`): each names the file a fault is in (`testing/FR-026`)."
  use ExUnit.Case, async: true

  Ops.Gates.SourceRules.load()

  alias Ops.Gates.SourceRules
  alias Ops.Gates.ProductRules.{AdapterReaders, StudioTimers}
  alias Ops.Gates.SourceRules.{AshWay, Core}

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp files(findings), do: Enum.map(findings, & &1.file)

  describe "the gatehouse behaviours" do
    @tag subject: "Ops.Gates.SourceRules/every-rule-module-implements-source-rules"
    test "every rule module implements Gatehouse.SourceRules" do
      for module <- [AdapterReaders, AshWay, Core, StudioTimers] do
        behaviours = List.flatten(Keyword.get_values(module.module_info(:attributes), :behaviour))
        assert Gatehouse.SourceRules in behaviours
      end
    end

    @tag subject: "Ops.Gates.SourceRules/axonn-s-checks-implement-gatehouse-check"
    test "Axonn's checks implement Gatehouse.Check, the surface ceiling never blocking" do
      for module <- [Ops.GateAnswers.Check, Ops.TestPutEnv.Check, Ops.JourneyActs.Check] do
        assert Gatehouse.Check.blocking?(module)
      end

      refute Gatehouse.Check.blocking?(Gatehouse.PackageSurface.Check)
    end
  end

  describe "a fault in a fresh tree is named" do
    @tag subject: "Ops.Gates.SourceRules/forbidden-call-in-new-lib-file"
    @tag :tmp_dir
    test "a forbidden call in a new lib file, for every call-site boundary", %{tmp_dir: dir} do
      for {name, call} <- [
            {"repository_writers", "Repository.commit(root, m, author)"},
            {"one_metering_seam", "Consumption.record_delegated(call, usage, meta)"},
            {"one_reference_search", "Discovery.search(query, opts)"},
            {"one_webauthn_seam", "Wax.authenticate(root, author)"}
          ] do
        rel = "apps/axonn_web/lib/stray_#{name}.ex"
        put(dir, rel, "defmodule Stray do\n  def go(root, author), do: #{call}\nend\n")

        assert rel in files(SourceRules.findings(dir, name)), "#{name}: #{call} was not named"
      end
    end

    @tag subject: "agents/FR-318/S3"
    @tag :tmp_dir
    test "a Req call outside Lagrange.Http and its exceptions is named", %{tmp_dir: dir} do
      put(dir, "packages/lagrange_platform/lib/lagrange/http.ex", "Req.request(opts)")

      put(
        dir,
        "apps/axonn/lib/stray.ex",
        "defmodule Stray do\n  def go, do: Req.get!(url)\nend\n"
      )

      put(dir, "apps/axonn/lib/prose.ex", ~s(@moduledoc "uses Req.get! underneath"))

      assert files(SourceRules.findings(dir, "req_through_http")) == ["apps/axonn/lib/stray.ex"]
      assert SourceRules.findings(dir, "http_calls_req") == []
    end

    @tag subject: "Ops.Gates.SourceRules/second-holder-refero-endpoint"
    @tag :tmp_dir
    test "a second holder of the Refero endpoint", %{tmp_dir: dir} do
      put(
        dir,
        "apps/axonn/lib/axonn/design/impatient.ex",
        ~s|Req.post("https://api.refero.design/mcp")|
      )

      assert "apps/axonn/lib/axonn/design/impatient.ex" in files(
               SourceRules.findings(dir, "refero_endpoint")
             )
    end

    @tag subject: "Ops.Gates.SourceRules/probe-route-outside-its-guard"
    @tag :tmp_dir
    test "a probe route outside its guard", %{tmp_dir: dir} do
      put(
        dir,
        "apps/axonn_web/lib/axonn_web/router.ex",
        ~s|live "/probe/interaction", InteractionProbeLive\n|
      )

      assert [_ | _] = SourceRules.findings(dir, "probe_routes_compiled_out")
    end
  end

  describe "the AST scans" do
    @tag subject: "Ops.Gates.SourceRules/raw-ecto-each-shape-it-claims"
    test "raw Ecto: each shape it claims, and prose not" do
      assert AshWay.raw?("Axonn.Repo.all(from(r in \"t\", select: r.id))")
      assert AshWay.raw?("alias Axonn.Repo\nRepo.update_all(q, set: [a: 1])")
      assert AshWay.raw?("import Ecto.Query, only: [from: 2]")
      assert AshWay.raw?("Ecto.Query.exclude(q, :select)")
      assert AshWay.raw?("Ecto.Adapters.SQL.query(Axonn.Repo, \"UPDATE t\", [])")
      assert AshWay.raw?("Lagrange.Resource.repo().all(from(r in \"t\", select: r.id))")
      assert AshWay.raw?("q |> Lagrange.Resource.repo().delete_all()")

      refute AshWay.raw?("Axonn.Repo.config() |> Keyword.fetch!(:database)")
      refute AshWay.raw?("if Axonn.Repo.in_transaction?(), do: :nested")
      refute AshWay.raw?("if Lagrange.Resource.repo().in_transaction?(), do: :nested")
      refute AshWay.raw?("@moduledoc \"use `Repo.all/1` and `import Ecto.Query`\"")
      refute AshWay.raw?("# Axonn.Repo.delete_all(q)\n:ok")
      refute AshWay.raw?("Ash.read!(Resource)")
    end

    @tag subject: "Ops.Gates.SourceRules/read-then-filter-each-shape-it"
    test "read then filter: each shape it claims, and prose not" do
      assert AshWay.read_then_filter?(
               "R |> Ash.read!(authorize?: false) |> Enum.filter(& &1.live)"
             )

      assert AshWay.read_then_filter?("q |> Ash.read!() |> Enum.sort_by(& &1.at) |> hd()")
      assert AshWay.read_then_filter?("Enum.reject(Ash.read!(R), &is_nil(&1.ref))")

      assert AshWay.read_then_filter?(
               "Lagrange.Engine.list_threads!(scope: s) |> Enum.find(&(&1.id == id))"
             )

      assert AshWay.read_then_filter?("Enum.count(Tenancy.list_tenants!(opts), & &1.active)")

      refute AshWay.read_then_filter?("R |> Ash.read!() |> Enum.map(& &1.id)")
      refute AshWay.read_then_filter?("rows = Ash.read!(R)\nEnum.filter(rows, & &1.live)")
      refute AshWay.read_then_filter?("R |> Ash.Query.filter(live) |> Ash.read!()")
      refute AshWay.read_then_filter?("@moduledoc \"never `Ash.read!() |> Enum.filter/2`\"")
      refute AshWay.read_then_filter?("# Ash.read!(R) |> Enum.filter(& &1.live)\n:ok")
    end

    @tag subject: "Ops.Gates.SourceRules/http-seam-each-client-it-claims"
    test "the HTTP seam: each client it claims, and prose not" do
      assert Core.speaks_http?(~s|Req.get("http://x")|)
      assert Core.speaks_http?("Req.new(url: url) |> Req.request()")
      assert Core.speaks_http?("HTTPoison.get!(url)")
      assert Core.speaks_http?(~s|:httpc.request(:get, {~c"http://x", []}, [], [])|)
      assert Core.speaks_http?("Finch.build(:get, url) |> Finch.request(MyFinch)")
      assert Core.speaks_http?(":hackney.get(url)")

      refute Core.speaks_http?(~s|@moduledoc "spoken with `Req`, never `:httpc`"|)
      refute Core.speaks_http?("# Req.get(url)\n:ok")
      refute Core.speaks_http?("case resp do\n  {:ok, %Req.Response{status: s}} -> s\nend")
      refute Core.speaks_http?("Fetch.get(url, opts)")
    end

    @tag subject: "Ops.Gates.SourceRules/mechanism-ref-parsing-named-comparing-not"
    test "mechanism_ref: parsing is named, comparing is not" do
      assert Ops.Gates.ProductRules.Core.parses_mechanism_ref(
               "x = String.split(record.mechanism_ref, \":\")"
             ) == [1]

      assert Ops.Gates.ProductRules.Core.parses_mechanism_ref(
               "if r.mechanism_ref =~ ~r/x/, do: 1"
             ) == [1]

      assert Ops.Gates.ProductRules.Core.parses_mechanism_ref(
               "# String.split(mechanism_ref, \":\")"
             ) == []

      assert Ops.Gates.ProductRules.Core.parses_mechanism_ref(
               "MapSet.member?(live, r.mechanism_ref)"
             ) == []
    end

    @tag subject: "Ops.Gates.SourceRules/adapter-s-readers-through-alias-as"
    test "the adapter's readers: through an alias, an as:, the full path and a capture; prose not" do
      aliased = "alias Lagrange.ModelAccess.Cli.Provenance\ndef run, do: Provenance.command()"
      renamed = "alias Lagrange.ModelAccess.Cli.Provenance, as: Cli\ndef run, do: Cli.command()"
      full = "def run, do: Lagrange.ModelAccess.Cli.Provenance.command()"

      captured =
        "alias Lagrange.ModelAccess.Cli.Launch\ndef run, do: Enum.map([], &Launch.terminate/1)"

      for source <- [aliased, renamed, full],
          do: assert(AdapterReaders.calls(source) == [{:command, 0}])

      assert AdapterReaders.calls(captured) == [{:terminate, 1}]

      prose = """
      defmodule Sample do
        # Cli.Provenance.command/0 is named here in a bare comment.
        @moduledoc "And `Cli.Provenance.warm/0` here."
        def run, do: :ok
      end
      """

      assert AdapterReaders.calls(prose) == []
    end
  end

  describe "no_runtime_atoms" do
    @tag subject: "Ops.Gates.SourceRules/runtime-atom-in-function-body"
    test "each way a function body makes an atom from a value is named" do
      for call <- [
            "String.to_atom(params[\"x\"])",
            "x |> String.to_atom()",
            "Enum.map(xs, &String.to_atom/1)",
            "List.to_atom(chars)",
            ":erlang.binary_to_atom(x, :utf8)",
            ":erlang.list_to_atom(x)",
            ~S(:"field_#{x}"),
            "Module.concat(web, Router)",
            "Module.concat([prefix, \"Repo\"])",
            "Jason.decode!(body, keys: :atoms)"
          ] do
        source = "defmodule Stray do\n  defp go(x) do\n    #{call}\n  end\nend\n"
        assert Core.runtime_atom_lines(source) == [3], call
      end
    end

    @tag subject: "Ops.Gates.SourceRules/compile-time-atom-allowed"
    test "an atom made at compile time, or from literals, is not named" do
      source = """
      defmodule Fine do
        @kinds Enum.map(~w(a b), &String.to_atom/1)
        @module Module.concat(__MODULE__, Child)
        for kind <- ~w(c d) do
          def unquote(String.to_atom(kind))(), do: unquote(:"is_\#{kind}")
        end

        defmacro name(x), do: String.to_atom(x)

        def go(x) do
          quote do: String.to_atom(unquote(x))
          {String.to_atom("lit"), Module.concat([Foo, "Bar"]), Module.concat(__MODULE__, Baz)}
          String.to_existing_atom(x)
          Jason.decode!(x, keys: :atoms!)
        end
      end
      """

      assert Core.runtime_atom_lines(source) == []
    end

    @tag subject: "Ops.Gates.SourceRules/runtime-atom-in-new-lib-file"
    @tag :tmp_dir
    test "a package lib file making an atom from a param is named", %{tmp_dir: dir} do
      rel = "packages/lagrange_gen/lib/stray.ex"

      put(
        dir,
        rel,
        "defmodule Stray do\n  def go(params), do: String.to_atom(params[\"x\"])\nend\n"
      )

      assert %{line: 2} =
               Enum.find(SourceRules.findings(dir, "no_runtime_atoms"), &(&1.file == rel))
    end
  end

  describe "the studio timer analyzer" do
    @reintroduced """
    defmodule Reintroduced do
      def start(socket) do
        Process.send_after(self(), {:preview_poll, 1}, 1_000)
        socket
      end

      def handle_info({:preview_poll, _cycle}, socket) do
        {:noreply, assign(socket, :preview_checking?, true)}
      end
    end
    """

    @tag subject: "Ops.Gates.SourceRules/unconditional-assign-on-timer-s-message"
    test "an unconditional assign on a timer's message is named; a conditional one is not" do
      assert [%{tag: :preview_poll, writes: writes}] =
               StudioTimers.analyze([{"r.ex", @reintroduced}])

      assert :assign in writes

      conditional =
        String.replace(@reintroduced, "{:noreply, assign(socket, :preview_checking?, true)}", """
        if changed?(socket) do
                {:noreply, assign(socket, :preview_checking?, true)}
              else
                {:noreply, socket}
              end
        """)

      assert StudioTimers.analyze([{"c.ex", conditional}]) == []
    end

    @tag subject: "Ops.Gates.SourceRules/handler-that-delegates-write-to-another"
    test "a handler that delegates the write to another module is followed" do
      scheduler = """
      defmodule Panel do
        def start_cycle(socket) do
          Process.send_after(self(), {:preview_poll, 1}, 1_000)
          socket
        end

        def poll_tick(socket, _cycle), do: assign(socket, :preview_checking?, true)
      end
      """

      handler = """
      defmodule View do
        def handle_info({:preview_poll, cycle}, socket) do
          {:noreply, Panel.poll_tick(socket, cycle)}
        end
      end
      """

      assert [%{file: "view.ex", tag: :preview_poll}] =
               StudioTimers.analyze([{"panel.ex", scheduler}, {"view.ex", handler}])
    end
  end

  describe "the host package" do
    @tag subject: "Ops.Gates.SourceRules.HostPackage/names-no-product"
    @tag :tmp_dir
    test "a product name in the package's roles, scripts or lib is named; its tests and the product's roles are not",
         %{tmp_dir: dir} do
      put(
        dir,
        "packages/lagrange_host/priv/ansible/roles/base/templates/a.j2",
        "{{ root }}/apps/x\n"
      )

      put(dir, "packages/lagrange_host/priv/bin/release.sh", "echo reelsberry\n")
      put(dir, "packages/lagrange_host/lib/lagrange_host.ex", "@tags ~w(sandbox_prewarm)\n")

      put(
        dir,
        "packages/lagrange_host/priv/ansible/roles/base/tasks/main.yml",
        "- name: neutral\n"
      )

      put(dir, "packages/lagrange_host/test/stub_test.exs", "reelsberry\n")
      put(dir, "ops/ansible/roles/ci/tasks/main.yml", "- name: tenant_storage\n")

      assert files(SourceRules.findings(dir, "host_package_names_no_product")) == [
               "packages/lagrange_host/lib/lagrange_host.ex",
               "packages/lagrange_host/priv/ansible/roles/base/templates/a.j2",
               "packages/lagrange_host/priv/bin/release.sh"
             ]
    end
  end

  describe "form recovery" do
    @tag subject: "Ops.Gates.ProductRules.FormRecovery/unrecoverable-live-form"
    @tag :tmp_dir
    test "a live form with a text input is named unless it recovers, keeps a draft or is marked",
         %{tmp_dir: dir} do
      input = ~s(<.input field={@form[:name]} type="text" />)

      for {name, open} <- [
            lost: ~s(<.form for={@form} id="f" phx-submit="save">),
            no_id: ~s(<.form for={@form} phx-change="edit" phx-submit="save">),
            recovers: ~s(<.form for={@form} id="f" phx-change="edit" phx-submit="save">),
            marked: ~s(<.form for={@form} phx-auto-recover="ignore" phx-submit="save">),
            dead: ~s(<.form for={@form} action="/save">)
          ] do
        put(
          dir,
          "apps/axonn_web/lib/#{name}.ex",
          "~H\"\"\"\n#{open}\n  #{input}\n</.form>\n\"\"\"\n"
        )
      end

      put(
        dir,
        "apps/axonn_web/lib/kept.ex",
        ~s[<form id="k" phx-submit="go">\n  <textarea name="t" {Draft.field("k")}></textarea>\n</form>\n]
      )

      put(
        dir,
        "apps/axonn_web/lib/checkbox.ex",
        ~s(<form id="c" phx-submit="go"><input type="checkbox" name="c" /></form>\n)
      )

      assert files(SourceRules.findings(dir, "form_recovery")) == [
               "apps/axonn_web/lib/lost.ex",
               "apps/axonn_web/lib/no_id.ex"
             ]
    end
  end
end
