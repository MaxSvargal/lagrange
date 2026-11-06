defmodule Mix.Tasks.Lagrange.Host.Playbook do
  use Boundary, classify_to: Lagrange.Platform.Application
  @shortdoc "Writes the product's host playbook from its extensions"

  @moduledoc """
  Writes the product's `site.yml` and `group_vars/all/extensions.yml` beside it from the
  extensions the product registers (`deployment/FR-095`): the kernel's roles, each registered
  extension's, each library's, then the product's own from its `roles.exs`. The variables
  file reads the framework's `services.env` with the product's overrides merged over it
  (`deployment/FR-053`), and holds the variables the product's name table lists
  (`deployment/FR-122`). The provisioner role the `names` section declares reaches the
  playbook as `lagrange_provisioner_role` (`deployment/FR-199`). The plays are the ones the
  inventory selects, and with the host play `group_vars/all/allocation.yml` holds each
  tenant's allocated row (`deployment/FR-227`, `deployment/FR-228`). A declaration the
  allocation refuses writes nothing, and so does a release not named as the product when an
  extension it registers writes runtime routes (`deployment/FR-237`).

      mix lagrange.host.playbook [--check]

  `--check` writes nothing and exits non-zero naming each file that differs, with its diff.
  As a gate step, `{:"host playbook", Mix.Tasks.Lagrange.Host.Playbook}` in the product's
  `.gatehouse.exs` fails `mix precommit` on the same drift.
  """
  @moduledoc tier: :public
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _args, _invalid} = OptionParser.parse(argv, strict: [check: :boolean])
    {dir, files} = derivation(File.cwd!())

    if opts[:check], do: check(dir, files), else: LagrangeHost.Playbook.write(dir, files)
  end

  @doc "Each derived file the committed playbook differs from, as gate findings."
  @spec findings(Path.t()) :: [map()]
  def findings(root) do
    {dir, files} = derivation(Path.expand(root))

    for {path, _diff} <- LagrangeHost.Playbook.drift(dir, files) do
      %{
        rule: "host playbook",
        file: Path.relative_to(Path.join(dir, path), Path.expand(root)),
        line: 1,
        message: "differs from its derivation; run `mix lagrange.host.playbook`"
      }
    end
  end

  defp derivation(root) do
    Mix.Task.run("app.config")
    config = LagrangeHost.load(root)
    registered = Enum.map(Lagrange.Platform.Application.extensions(), &elem(&1, 0))

    with %{kind: :product} <- config,
         {:error, message} <-
           LagrangeHost.Edge.namespace(
             config.release,
             Lagrange.Config.product_slug(),
             registered,
             LagrangeHost.Playbook.package_dirs()
           ),
         do: Mix.raise("lagrange.host.playbook writes nothing: " <> message)

    services = Path.join(Lagrange.Product.framework_root(), "services.env")

    pins =
      if File.regular?(services), do: LagrangeHost.Playbook.pins(File.read!(services)), else: []

    {variables, named} = named_by_the_table()

    files =
      LagrangeHost.Playbook.derive(
        config,
        root,
        registered,
        LagrangeHost.Playbook.package_dirs(),
        pins,
        variables,
        named
      )

    {LagrangeHost.Playbook.dir(config, root), files}
  end

  defp named_by_the_table do
    case Lagrange.Config.fetch_env(:lagrange_kernel, :product) do
      {:ok, product} ->
        {Lagrange.Product.Names.variables(product),
         %{"lagrange_provisioner_role" => Lagrange.Product.Names.table(product).provisioner_role}}

      :error ->
        {[], %{}}
    end
  end

  defp check(dir, files) do
    case LagrangeHost.Playbook.drift(dir, files) do
      [] ->
        Mix.shell().info("lagrange.host.playbook: up to date")

      drifted ->
        for {path, diff} <- drifted,
            do: Mix.shell().error("#{Path.join(dir, path)} differs from its derivation\n#{diff}")

        Mix.raise(
          "lagrange.host.playbook: run `mix lagrange.host.playbook` to rewrite " <>
            Enum.map_join(drifted, ", ", &elem(&1, 0))
        )
    end
  end
end
