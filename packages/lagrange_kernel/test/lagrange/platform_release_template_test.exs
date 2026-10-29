defmodule Lagrange.Platform.Release.TemplateTest do
  @moduledoc "`Lagrange.Platform.Release.Template.build/2`: the migrations a product suite's template build runs."
  use ExUnit.Case, async: true

  alias Lagrange.Platform.Release.Template
  alias Lagrange.Platform.RowLevelSecurity

  @packages Path.expand("../../..", __DIR__)

  defp product_paths do
    Enum.map(
      ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
         lagrange_model_access/priv/repo lagrange_engine/priv/repo
         lagrange_observability/priv/repo lagrange_kernel/dev/standalone),
      &Path.join([@packages, &1, "migrations"])
    )
  end

  defp migration_paths(args),
    do:
      args
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.flat_map(fn
        ["--migrations-path", path] -> [path]
        _ -> []
      end)

  @tag subject: "Lagrange.Platform.Release.Template.build/2/migrates-every-tenant-table"
  test "a product-style path list still migrates every tenant table the build's config declares" do
    {_dir, args, _env} = Template.build(product_paths(), Mix.Project.deps_path())

    sources =
      args
      |> migration_paths()
      |> Enum.flat_map(&Path.wildcard(Path.join(&1, "*.exs")))
      |> Enum.map_join("\n", &File.read!/1)

    missing =
      Enum.reject(RowLevelSecurity.tables(), &(sources =~ ~r/table\(:#{&1}\b|table\("#{&1}"/))

    assert "test_token_counters" in RowLevelSecurity.tables()
    assert missing == []
  end

  @tag subject: "Lagrange.Platform.Release.Template.build/2/version-collision-names-both-files"
  @tag :tmp_dir
  test "a product migration sharing a version with a framework one stops the build, naming both",
       %{tmp_dir: dir} do
    [framework] =
      Path.wildcard(
        Path.join(
          @packages,
          "lagrange_kernel/test/support/migrations/*_add_test_token_counters.exs"
        )
      )

    version = framework |> Path.basename() |> String.split("_") |> hd()
    product = Path.join(dir, "#{version}_add_widgets.exs")
    File.write!(product, "")

    message =
      assert_raise(ArgumentError, fn ->
        Template.build([dir | product_paths()], Mix.Project.deps_path())
      end).message

    assert message =~ "migration version #{version}"
    assert message =~ product
    assert message =~ framework
  end
end
