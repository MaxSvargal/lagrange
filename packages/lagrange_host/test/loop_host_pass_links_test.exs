# protects: a clone's recorded-pass stores take the name its store setting gives and link to the shared store's plain entries, the shared store's entries under that name are merged into the plain ones and left as links to them, and a second run changes nothing (deployment/FR-263/S4, S5)
defmodule LagrangeHost.LoopHostPassLinksTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @helper Path.expand("../priv/ansible/roles/loop_host/files/lagrange-pass-links", __DIR__)
  @stores ~w(passes skipped failed durations steady steps)

  defp clone(dir, settings) do
    clone = Path.join(dir, "clone")
    File.mkdir_p!(clone)
    {_, 0} = System.cmd("git", ["init", "-q", clone])
    if settings, do: File.write!(Path.join(clone, ".gatehouse.exs"), settings)
    shared = Path.join(dir, "demo.passes")
    File.mkdir_p!(shared)
    {clone, shared}
  end

  defp links(clone, shared), do: System.cmd(@helper, [clone, shared], stderr_to_stdout: true)

  @tag scenario: "deployment/FR-263/S4"
  test "S4 the clone's stores take the name its store setting gives", %{tmp_dir: dir} do
    {clone, shared} = clone(dir, ~s|[tests: [\n    store: "lagrange-test-passes",\n  ]]\n|)
    File.mkdir_p!(Path.join(clone, ".git/lagrange-test-passes"))
    File.write!(Path.join(clone, ".git/lagrange-test-passes/k1"), "")

    assert {"linked\n", 0} = links(clone, shared)

    for n <- @stores do
      assert File.read_link!(Path.join(clone, ".git/lagrange-test-#{n}")) == Path.join(shared, n)
      assert File.read_link!(Path.join(shared, "lagrange-test-#{n}")) == n
    end

    assert File.regular?(Path.join(shared, "passes/k1"))
    assert File.regular?(Path.join(shared, "lagrange-test-passes/k1"))
    assert {"", 0} = links(clone, shared)
  end

  @tag scenario: "deployment/FR-263/S5"
  test "S5 the shared store's entry under the setting's name is merged into the plain one",
       %{tmp_dir: dir} do
    {clone, shared} = clone(dir, nil)
    File.mkdir_p!(Path.join(shared, "passes"))
    File.write!(Path.join(shared, "passes/old"), "")
    File.mkdir_p!(Path.join(shared, "gatehouse-test-passes"))
    File.write!(Path.join(shared, "gatehouse-test-passes/new"), "")
    File.write!(Path.join(shared, "gatehouse-test-passes/old"), "kept")
    File.ln_s!(Path.join(shared, "passes"), Path.join(clone, ".git/gatehouse-test-passes"))

    assert {"linked\n", 0} = links(clone, shared)

    assert File.read_link!(Path.join(shared, "gatehouse-test-passes")) == "passes"

    assert File.read_link!(Path.join(clone, ".git/gatehouse-test-passes")) ==
             Path.join(shared, "passes")

    assert File.ls!(Path.join(shared, "passes")) |> Enum.sort() == ["new", "old"]
    assert File.read!(Path.join(shared, "passes/old")) == ""
    assert {"", 0} = links(clone, shared)
  end
end
