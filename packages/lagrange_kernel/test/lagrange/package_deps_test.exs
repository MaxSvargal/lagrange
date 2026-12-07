defmodule Lagrange.PackageDepsTest do
  @moduledoc "A package declares what a product's tests compile (`platform/FR-319`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @packages Path.expand("../../..", __DIR__)

  @tag subject: "platform/FR-319/S2"
  test "an optional dependency the package's compile reaches is named with package, dependency and line",
       %{tmp_dir: tmp} do
    root = fixture_packages(tmp)

    assert violations(root) == [
             "hidden/mix.exs:5 igniter is optional: true and lib/hidden.ex calls it outside Code.ensure_loaded?/1"
           ]
  end

  @tag subject: "platform/FR-319/S2/only-test-stack"
  test "a package a product takes only: :test does not limit its own stack with only:", %{
    tmp_dir: tmp
  } do
    root = fixture_packages(tmp)

    assert only_test_violations(root) == [
             "kit_web/mix.exs:6 phoenix_test is limited with only: in a package its usage rules take only: :test"
           ]
  end

  @tag subject: "platform/FR-319/S2/real-tree"
  test "every real package declares what its compile needs" do
    assert violations(@packages) == []
    assert only_test_violations(@packages) == []
  end

  defp fixture_packages(root) do
    write(root, "hidden/mix.exs", """
    defmodule Hidden.MixProject do
      use Mix.Project
      defp deps do
        [
          {:igniter, "~> 0.6", optional: true},
          {:req, "~> 0.5", optional: true}
        ]
      end
    end
    """)

    write(root, "hidden/lib/hidden.ex", """
    defmodule Hidden do
      def run(igniter), do: Igniter.create_new_file(igniter, "a", "b")
    end
    """)

    write(root, "guarded/mix.exs", """
    defmodule Guarded.MixProject do
      use Mix.Project
      defp deps, do: [{:igniter, "~> 0.6", optional: true}]
    end
    """)

    write(root, "guarded/lib/guarded.ex", """
    if Code.ensure_loaded?(Igniter) do
      defmodule Guarded do
        def run(igniter), do: Igniter.create_new_file(igniter, "a", "b")
      end
    end
    """)

    write(root, "kit_web/mix.exs", """
    defmodule KitWeb.MixProject do
      use Mix.Project
      defp deps do
        [
          {:phoenix, "~> 1.8"},
          {:phoenix_test, "~> 0.12", only: :test, runtime: false},
          {:lagrange_kernel, path: "../k", only: :test, optional: true}
        ]
      end
    end
    """)

    write(root, "kit_web/usage-rules.md", "- Depend on it with `env: Mix.env(), only: :test`.\n")
    root
  end

  defp write(root, path, content) do
    file = Path.join(root, path)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, content)
  end

  defp violations(root) do
    for mix <- Path.wildcard(Path.join(root, "*/mix.exs")),
        pkg = Path.dirname(mix),
        {name, line, opts} <- deps(mix),
        opts[:optional] == true,
        opts[:only] == nil,
        file <- unguarded(pkg, name),
        do:
          "#{Path.basename(pkg)}/mix.exs:#{line} #{name} is optional: true and #{Path.relative_to(file, pkg)} calls it outside Code.ensure_loaded?/1"
  end

  defp only_test_violations(root) do
    for mix <- Path.wildcard(Path.join(root, "*/mix.exs")),
        pkg = Path.dirname(mix),
        File.read(Path.join(pkg, "usage-rules.md")) |> taken_only_test?(),
        {name, line, opts} <- deps(mix),
        opts[:only] != nil,
        opts[:optional] != true,
        do:
          "#{Path.basename(pkg)}/mix.exs:#{line} #{name} is limited with only: in a package its usage rules take only: :test"
  end

  defp taken_only_test?({:ok, rules}), do: rules =~ "only: :test"
  defp taken_only_test?(_), do: false

  defp unguarded(pkg, name) do
    module = name |> Atom.to_string() |> Macro.camelize()
    call = Regex.compile!("(^|[^A-Za-z_\"'.])#{module}\\.[a-z]")

    for file <- Path.wildcard(Path.join(pkg, "lib/**/*.ex")),
        source = File.read!(file),
        source =~ call,
        not (source =~ "Code.ensure_loaded?(#{module}"),
        do: file
  end

  defp deps(mix) do
    {_ast, found} =
      mix
      |> File.read!()
      |> Code.string_to_quoted!(literal_encoder: &{:ok, {:__block__, &2, [&1]}})
      |> Macro.prewalk([], fn
        {:{}, meta, [name | rest]} = node, acc -> {node, collect(name, rest, meta, acc)}
        {:__block__, meta, [{name, opts}]} = node, acc -> {node, collect(name, [opts], meta, acc)}
        node, acc -> {node, acc}
      end)

    Enum.reverse(found)
  end

  defp collect(name, rest, meta, acc) do
    with name when is_atom(name) <- plain(name),
         opts when is_list(opts) <- plain(List.last(rest)),
         true <- Keyword.keyword?(opts) do
      [{name, meta[:line], opts} | acc]
    else
      _ -> acc
    end
  end

  defp plain({:__block__, _, [value]}), do: plain(value)
  defp plain(list) when is_list(list), do: Enum.map(list, &plain/1)
  defp plain({key, value}), do: {plain(key), plain(value)}
  defp plain(value) when is_atom(value) or is_binary(value) or is_boolean(value), do: value
  defp plain(_), do: :unreadable
end
