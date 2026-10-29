defmodule Lagrange.Platform.Starter do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The files of a starter product (`platform/FR-065`): the product
  declaration, the platform boot, a repo, the `Note` resource and the
  `summarize` pipeline, rendered from `priv/templates/starter`.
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
  `packages:` is the directory holding the framework's packages, relative
  to the product, for path dependencies; without it they come from Hex.
  """
  @spec files(String.t(), keyword()) :: %{String.t() => String.t()}
  def files(app, opts \\ []) do
    assigns = [app: app, module: Macro.camelize(app), deps: deps(opts[:packages])]
    root = templates()

    for template <- Path.wildcard(Path.join(root, "**/*.eex"), match_dot: true), into: %{} do
      path = template |> Path.relative_to(root) |> String.replace("__app__", app)
      {String.replace_suffix(path, ".eex", ""), EEx.eval_file(template, assigns: assigns)}
    end
  end

  @doc "The directory of the starter's templates."
  @spec templates() :: Path.t()
  def templates, do: Path.join(:code.priv_dir(:lagrange_kernel), "templates/starter")

  defp deps(packages) do
    runtime = for package <- @packages, do: dep(package, packages, "env: Mix.env()")
    igniter = ~s(      {:igniter, "~> 0.6", only: [:dev, :test]})
    Enum.join(runtime ++ [dep(:lagrange_test_kit, packages, "only: :test"), igniter], ",\n")
  end

  defp dep(package, nil, opts), do: ~s(      {:#{package}, "~> 0.1", #{opts}})

  defp dep(package, packages, opts),
    do: ~s(      {:#{package}, path: "#{Path.join(packages, to_string(package))}", #{opts}})
end
