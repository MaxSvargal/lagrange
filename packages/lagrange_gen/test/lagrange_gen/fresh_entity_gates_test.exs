defmodule LagrangeGen.FreshEntityGatesTest do
  @moduledoc """
  `verification/FR-1254`: an entity generated into an app that holds
  `lagrange_resource` and names a product module is verified from its first
  commit; in another app the generator writes no verification.
  """
  # protects: verification/FR-1254
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 600_000

  @web ~r{^(assets/|lib/shop_web|lib/shop/application\.ex|test/pages_test|test/support/conn_case)}

  # The base template's own finding, which the host's TLS proxy answers.
  @reviewed "check\tfile\tline_text\treason\nConfig.HTTPS\tconfig/prod.exs\t\tTLS ends at the host's proxy.\n"

  @git ~w(-c core.hooksPath=/dev/null -c user.name=t -c user.email=t@example.com)

  @web_boundary """
  defmodule ShopWeb do
    @moduledoc false
    use Boundary, check: [in: false, out: false]
  end
  """

  # The entity's actions as the generator leaves them.
  @actions ~w(read destroy create update for_visitor)

  @product """
  defmodule Shop.ExamplesProduct do
    @moduledoc false
    @behaviour Lagrange.Examples.Product

    @impl true
    def tenant(_opts), do: %{id: Ash.UUID.generate()}

    @impl true
    def actor(:visitor, tenant), do: %{id: Ash.UUID.generate(), tenant_id: tenant.id}

    @impl true
    def tenant_state(tenant, :active), do: tenant

    @impl true
    def member, do: :visitor

    @impl true
    def actor_kinds, do: [:visitor]

    @impl true
    def tenant_states, do: [:active]

    @impl true
    def scope(tenant, actor), do: %{tenant: tenant.id, actor: actor}
  end
  """

  describe "verification/FR-1254/S1" do
    @describetag scenario: "verification/FR-1254/S1"

    @tag subject: "verification/FR-1254/S1/a-fresh-entity"
    test "a fresh entity of a product passes precommit and the inventory in gate mode unedited",
         %{tmp_dir: dir} do
      write(dir, generated(product()))

      {output, status} = mix(dir, ["precommit"])
      assert status == 0, output
      for step <- ~w(compile format sobelow), do: assert(output =~ ~r{^  #{step} +ok }m)

      {output, status} = mix(dir, ["lagrange_test_kit.inventory"])
      assert status == 0, output
      assert output =~ ~r/^inventory: [1-9]\d* facts, \d+ covered, 0 custom, 0 uncovered$/m
      facts = output |> String.split("Shop.Content.Stock.Item: ", parts: 2) |> List.last()

      for action <- @actions, kind <- ~w(action outcome) do
        assert facts =~ ~r/^  #{kind} :#{action}  Shop\.Content\.Stock\.Item\//m
      end
    end

    @tag subject: "verification/FR-1254/S1/one-row-per-outcome"
    test "each action has a companion with one row per outcome, and the domain its kit use" do
      files = generated(product(), ["Note", "title:string:required", "body:string"])
      resource = files["lib/shop/content/note.ex"]

      assert resource =~ "Lagrange.Resource.Verification"
      assert resource =~ "outcomes(:create, [:ok, {:invalid, :title}])"
      assert resource =~ "outcomes(:update, [:ok, {:invalid, :title}])"
      assert resource =~ "outcomes(:destroy, [:ok])"

      companion = files["test/shop/content/note_examples_test.exs"]
      for action <- @actions, do: assert(companion =~ "for: {Shop.Content.Note, :#{action}}")

      assert companion =~
               ~r/:without_title, input: %\{[^}]*title: nil[^}]*\} -> \{:invalid, :title\}/

      laws = files["test/shop/content_laws_test.exs"]
      assert laws =~ "use LagrangeTestKit.Laws, domains: [Shop.Content]"
    end
  end

  describe "an app without the package or the product module" do
    @describetag scenario: "verification/FR-1254/S1"

    for {name, files} <- [
          {"no lagrange_resource", :no_dependency},
          {"no product module", :no_product}
        ] do
      @tag subject: "verification/FR-1254/S1/#{files}"
      test "an app with #{name} gets the resource, its test and the boundary entry alone" do
        files = generated(base(unquote(files)))

        refute files["lib/shop/content/stock/item.ex"] =~ "erification"
        assert files["test/shop/content/stock/item_test.exs"] =~ "use Shop.DataCase"
        assert files["lib/shop/content.ex"] =~ "exports: [Stock.Item]"
        assert Enum.filter(Map.keys(files), &(&1 =~ ~r/_(examples|laws)_test\.exs$/)) == []
      end
    end
  end

  defp base(:no_dependency), do: configured(no_package(LagrangeGen.Base.files("shop", "plain")))

  defp base(:no_product), do: LagrangeGen.Base.files("shop", "plain")

  defp product do
    LagrangeGen.Base.files("shop", "plain")
    |> configured()
    |> Map.put("test/support/examples_product.ex", @product)
    |> Map.put("mix.lock", "%{}\n")
    |> Map.put(".sobelow-skips.tsv", @reviewed)
  end

  defp config do
    """

    config :lagrange_resource, examples_product: Shop.ExamplesProduct
    config :lagrange_test_kit, inventory: :gate
    """
  end

  defp configured(files), do: Map.update!(files, "config/test.exs", &(&1 <> config()))

  defp no_package(files) do
    Map.update!(files, "mix.exs", fn mix ->
      dependency = ~s(      {:lagrange_resource, path: "vendor/lagrange_resource"},\n)
      true = mix =~ dependency
      String.replace(mix, dependency, "")
    end)
  end

  # The app's files after the generators ran on it.
  defp generated(files, entity \\ ["Stock.Item", "name:string", "qty:decimal"]) do
    [app_name: :shop, files: files]
    |> Igniter.Test.test_project()
    |> Igniter.compose_task("lagrange_gen.gen.backend", [])
    |> Igniter.compose_task("lagrange_gen.gen.entity", entity)
    |> Map.fetch!(:rewrite)
    |> Enum.into(files, &{Rewrite.Source.get(&1, :path), Rewrite.Source.get(&1, :content)})
  end

  # The app without its web layer and its dependency list, over this suite's own build.
  # Its boundary is the web layer's, for the support modules the generators put there.
  defp write(dir, files) do
    files = Map.put(files, "lib/shop_web.ex", @web_boundary)

    for {path, source} <- files, path == "lib/shop_web.ex" or not (path =~ @web) do
      path = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, own_build(Path.basename(path), source))
    end

    for args <- [~w(init -q -b main), ~w(commit -q --allow-empty -m base)] do
      {_output, 0} = System.cmd("git", @git ++ args, cd: dir, env: [{"GIT_DIR", nil}])
    end
  end

  defp own_build("mix.exs", source) do
    source
    |> String.replace(~r/  defp deps do\n.*?\n  end\n/s, "  defp deps, do: []\n")
    |> String.replace("deps: deps(),", "deps: deps(),\n      prune_code_paths: false,")
    |> String.replace(~r{ +mod: [^\n]*\n}, "")
    |> String.replace(
      "[:logger]",
      "[:logger, :ash_postgres, :lagrange_resource, :lagrange_test_kit]"
    )
    |> String.replace(~r/ +# Without this listener[^\n]*\n +listeners: [^\n]*\n/, "")
  end

  # The dependencies the formatter imports are no dependency of this build.
  defp own_build(".formatter.exs", source) do
    {formatter, _binding} = Code.eval_string(source)
    {imported, formatter} = Keyword.pop!(formatter, :import_deps)

    locals =
      Enum.flat_map(imported, fn dep ->
        file = Path.join(Mix.Project.deps_paths()[dep], ".formatter.exs")
        {exported, _binding} = Code.eval_file(file)
        exported[:export][:locals_without_parens] || []
      end)

    formatter = formatter ++ [locals_without_parens: locals]
    [formatter |> inspect(limit: :infinity) |> Code.format_string!(), "\n"]
  end

  defp own_build(_file, source), do: source

  defp mix(dir, args) do
    libs = :lagrange_gen |> :code.lib_dir() |> Path.dirname()

    db =
      for name <- ~w(HOST PORT NAME USER PASSWORD),
          do: {"LAGRANGE_DB_#{name}", if(name == "PORT", do: "5432", else: "localhost")}

    System.cmd("mix", args,
      cd: dir,
      env:
        [
          {"MIX_ENV", "test"},
          {"ERL_LIBS", libs},
          {"MIX_DEPS_PATH", nil},
          {"MIX_BUILD_PATH", nil},
          {"GATEHOUSE_ACTOR", nil},
          {"GIT_DIR", nil},
          {"GATEHOUSE_LOAD_PER_CPU", "1000"}
        ] ++ db,
      stderr_to_stdout: true
    )
  end
end
