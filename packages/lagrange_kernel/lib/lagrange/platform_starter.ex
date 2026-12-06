defmodule Lagrange.Platform.Starter do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The files of a starter product (`platform/FR-065`): the product
  declaration, the platform boot, a repo, the `Note` resource, the
  `summarize` pipeline and its gates with their connection ceiling
  (`platform/FR-089`), spelled from `priv/templates/starter`.
  """

  @packages [
    :lagrange_kernel,
    :lagrange_billing,
    :lagrange_storage,
    :lagrange_engine,
    :lagrange_model_access,
    :lagrange_resource
  ]

  @doc """
  Each file of a starter whose OTP application is `app`, by its path.
  `packages:` is the `packages` directory of a framework checkout, relative
  to the product, for path dependencies that `mix.exs` resolves through
  `lagrange/1`, which reads `LAGRANGE_PATH` first (`platform/FR-079`);
  without it they come from Hex.
  """
  @spec files(String.t(), keyword()) :: %{String.t() => String.t()}
  def files(app, opts \\ []) do
    packages = opts[:packages]
    module = Macro.camelize(app)
    root = templates()

    for template <- Path.wildcard(Path.join(root, "**/*"), match_dot: true),
        File.regular?(template),
        into: %{} do
      source =
        template
        |> File.read!()
        |> String.replace("MyApp", module)
        |> String.replace("my_app", app)
        |> String.replace("      MY_APP_DEPS", deps(packages))
        |> String.replace("  MY_APP_LAGRANGE\n\n", lagrange(packages))

      {template |> Path.relative_to(root) |> String.replace("__app__", app), source}
    end
  end

  @doc "The directory of the starter's templates."
  @spec templates() :: Path.t()
  def templates, do: Path.join(:code.priv_dir(:lagrange_kernel), "templates/starter")

  defp deps(packages) do
    runtime = for package <- @packages, do: dep(package, packages, nil)
    igniter = ~s(      {:igniter, "~> 0.6", only: [:dev, :test]})
    override = if packages, do: ", override: true", else: ""
    gatehouse = dep(:gatehouse, packages, "only: [:dev, :test], runtime: false" <> override)
    test_kit = dep(:lagrange_test_kit, packages, "only: :test" <> override)
    Enum.join(runtime ++ [test_kit, gatehouse, igniter], ",\n")
  end

  defp dep(package, nil, nil), do: ~s[      {:#{package}, "~> 0.1", env: Mix.env()}]
  defp dep(package, nil, opts), do: ~s(      {:#{package}, "~> 0.1", #{opts}})
  defp dep(package, _packages, nil), do: "      {:#{package}, lagrange(:#{package})}"

  defp dep(package, _packages, opts),
    do: "      {:#{package}, lagrange(:#{package}) ++ [#{opts}]}"

  defp lagrange(nil), do: ""

  defp lagrange(packages) do
    unless Path.basename(packages) == "packages",
      do: raise(ArgumentError, "packages: names a checkout's packages directory, got #{packages}")

    """
      defp lagrange(name) do
        checkout = System.get_env("LAGRANGE_PATH") || Path.expand(#{inspect(Path.dirname(packages))}, __DIR__)
        [path: Path.join([checkout, "packages", Atom.to_string(name)]), env: Mix.env()]
      end

    """
  end
end
