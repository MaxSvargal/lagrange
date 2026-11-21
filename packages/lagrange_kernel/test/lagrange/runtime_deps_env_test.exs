defmodule Lagrange.RuntimeDepsEnvTest do
  @moduledoc "Every in-repo path dependency on a runtime package carries `env: Mix.env()` (`testing/FR-1464`)."
  use ExUnit.Case, async: true

  @packages Path.expand("../../..", __DIR__)

  @tag subject: "testing/FR-1464/S3/a-runtime-dependency-without-the-environment-option"
  test "a path dependency on a runtime package without env: is named with its file and line" do
    source = """
    defmodule Fixture.MixProject do
      use Mix.Project

      defp deps do
        [
          {:lagrange_kernel, path: "../lagrange_kernel", env: Mix.env()},
          {:lagrange_payments, path: "../lagrange_payments"},
          {:lagrange_billing,
           path: "../lagrange_billing", only: :test},
          {:lagrange_gen, path: "../lagrange_gen", runtime: false},
          {:req, "~> 0.5"}
        ]
      end
    end
    """

    assert missing("fixture/mix.exs", source, runtime_packages()) == [
             "fixture/mix.exs:7 lagrange_payments",
             "fixture/mix.exs:8 lagrange_billing"
           ]
  end

  @tag subject: "testing/FR-1464/S3/a-runtime-dependency-without-the-environment-option"
  test "every package declares its runtime Lagrange dependencies with env: Mix.env()" do
    runtime = runtime_packages()

    misses =
      for mix <- Path.wildcard(Path.join(@packages, "*/mix.exs")),
          miss <-
            missing(Path.relative_to(mix, Path.dirname(@packages)), File.read!(mix), runtime),
          do: miss

    assert misses == [],
           "declare each with `env: Mix.env()`, so it compiles in the depending project's environment:\n" <>
             Enum.join(misses, "\n")
  end

  defp runtime_packages do
    extensions =
      for mix <- Path.wildcard(Path.join(@packages, "*/mix.exs")),
          File.read!(mix) =~ "lagrange_extensions:",
          do: mix |> Path.dirname() |> Path.basename() |> String.to_atom()

    [:lagrange_kernel, :lagrange_resource, :lagrange_payments | extensions]
  end

  defp missing(file, source, runtime) do
    {_ast, misses} =
      source
      |> Code.string_to_quoted!(literal_encoder: &{:ok, {:__block__, &2, [&1]}})
      |> Macro.prewalk([], fn
        {:__block__, meta, [{{:__block__, _, [name]}, opts}]} = node, acc
        when is_atom(name) and is_list(opts) ->
          keys = Enum.map(opts, &key/1)

          if name in runtime and :path in keys and :env not in keys,
            do: {node, ["#{file}:#{meta[:line]} #{name}" | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(misses)
  end

  defp key({{:__block__, _, [key]}, _value}), do: key
  defp key(_other), do: nil
end
