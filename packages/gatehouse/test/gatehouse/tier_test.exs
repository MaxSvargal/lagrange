defmodule Gatehouse.TierTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Graph.Surface
  alias Gatehouse.Tier

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @framework %{
    "api.snapshot" => "module Fw.Open\n",
    "lib/fw/open.ex" =>
      "defmodule Fw.Open do\n  @moduledoc \"Open.\"\n  @moduledoc tier: :public\nend\n",
    "lib/fw/hidden.ex" => "defmodule Fw.Hidden do\n  @moduledoc false\nend\n",
    "lib/fw/inner.ex" => "defmodule Fw.Inner do\n  @moduledoc tier: :internal\nend\n",
    "lib/fw/kit.ex" => "defmodule Fw.Kit do\n  @moduledoc tier: :extension\nend\n"
  }

  defp put(dir, files) do
    for {rel, body} <- files do
      path = Path.join(dir, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    dir
  end

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp product(dir, files) do
    framework = put(Path.join(dir, "elsewhere/packages/fw"), @framework)
    root = put(Path.join(dir, "product"), files)
    git(root, ~w(init -b main -q))
    git(root, ~w(add -A))

    git(
      root,
      ~w(-c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm base)
    )

    {root, [framework]}
  end

  defp uses(module),
    do: "defmodule P.M#{System.unique_integer([:positive])} do\n  #{inspect(module)}.x()\nend\n"

  @tag scenario: "testing/FR-293/S1"
  test "a new internal reference past the ceiling fails naming the module and file", %{
    tmp_dir: dir
  } do
    {root, fw} = product(dir, %{"tier.ceiling" => "# header\n1\n", "lib/a.ex" => uses(Fw.Hidden)})
    put(root, %{"test/b_test.exs" => uses(Fw.Inner), "lib/c.ex" => uses(Fw.Open)})

    assert {:error, report} = Tier.verdict(root, "tier.ceiling", fw)
    assert report =~ "2 internal framework modules named, over the 1"
    assert report =~ "Fw.Inner  test/b_test.exs"
    refute report =~ "Fw.Hidden"
    refute report =~ "Fw.Open"
  end

  @tag scenario: "testing/FR-293/S2"
  test "a falling count passes and prints the lower ceiling", %{tmp_dir: dir} do
    {root, fw} =
      product(dir, %{
        "tier.ceiling" => "2\n",
        "lib/a.ex" => uses(Fw.Hidden),
        "lib/b.ex" => uses(Fw.Inner)
      })

    File.rm!(Path.join(root, "lib/b.ex"))

    assert {:ok, report} = Tier.verdict(root, "tier.ceiling", fw)
    assert report =~ "lower tier.ceiling to 1"
  end

  @tag scenario: "testing/FR-293/S3"
  test "a missing ceiling file fails naming the path and today's count", %{tmp_dir: dir} do
    {root, fw} = product(dir, %{"lib/a.ex" => uses(Fw.Hidden), "lib/k.ex" => uses(Fw.Kit)})

    assert {:error, report} = Tier.verdict(root, "openspec/tier.ceiling", fw)
    assert report =~ "no ceiling at openspec/tier.ceiling"
    assert report =~ "commit 1 there"
  end

  @tag scenario: "testing/FR-293/S4"
  test "a swap at equal count passes and names the newly named module", %{tmp_dir: dir} do
    {root, fw} = product(dir, %{"tier.ceiling" => "1\n", "lib/a.ex" => uses(Fw.Hidden)})
    put(root, %{"lib/a.ex" => uses(Fw.Inner)})

    assert {:ok, report} = Tier.verdict(root, "tier.ceiling", fw)
    assert report =~ "at the ceiling"
    assert report =~ "newly named:\n  Fw.Inner  lib/a.ex"
  end

  test "an alias, a multi-alias and a name in a comment count by what the AST names", %{
    tmp_dir: dir
  } do
    {root, fw} =
      product(dir, %{
        "lib/a.ex" => """
        defmodule P.A do
          # Fw.Kit is fine, Fw.Gone is not a module
          alias Fw.{Hidden, Open}
          alias Fw.Inner, as: I
          def x, do: {Hidden.x(), Open.x(), I.x()}
        end
        """
      })

    assert [{Fw.Hidden, "lib/a.ex"}, {Fw.Inner, "lib/a.ex"}] =
             Tier.references(root, Tier.framework(fw))
  end

  @tag scenario: "testing/FR-293/S5"
  test "the framework is read from the path the product's build resolves", %{tmp_dir: dir} do
    framework =
      put(Path.join(dir, "checkout/packages/tier_fw"), %{
        "mix.exs" =>
          "defmodule TierFw.MixProject do\n  use Mix.Project\n  def project, do: [app: :tier_fw, version: \"0.1.0\"]\nend\n",
        "api.snapshot" => "module TierFw.Open\n",
        "lib/hidden.ex" => "defmodule TierFw.Hidden do\n  @moduledoc false\nend\n"
      })

    product =
      put(Path.join(dir, "product"), %{
        "mix.exs" =>
          "defmodule TierProduct.MixProject do\n  use Mix.Project\n  def project, do: [app: :tier_product, version: \"0.1.0\", deps: [{:tier_fw, path: System.get_env(\"TIER_FW_PATH\") || \"deps/tier_fw\"}]]\nend\n",
        "lib/p.ex" => "defmodule TierProduct do\n  def x, do: TierFw.Hidden.x()\nend\n",
        "tier.ceiling" => "1\n"
      })

    git(product, ~w(init -b main -q))

    {paths, 0} =
      System.cmd(
        "mix",
        ~w(run --no-compile --no-deps-check --no-start -e) ++
          [~s{IO.write(Enum.join(Map.values(Mix.Project.deps_paths()), "\\n"))}],
        cd: product,
        env: [{"TIER_FW_PATH", framework}, {"MIX_ENV", "dev"}, {"MIX_DEPS_PATH", nil}]
      )

    packages = Surface.packages(String.split(paths, "\n", trim: true))
    assert packages == [framework]
    assert {:ok, report} = Tier.verdict(product, "tier.ceiling", packages)
    assert report =~ "1 internal framework modules named, at the ceiling"
  end
end
