defmodule Gatehouse.CopiesExemptionsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Copies, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @original """
  defmodule Gatehouse.OpenSpec.Approve do
    @moduledoc "Approves an OpenSpec change."
    @moduledoc tier: :public

    def run(change, opts), do: {change, opts}
    def status(text), do: String.trim(text)
    def finding(change, message), do: {change, message}
  end
  """

  @copy """
  defmodule Fixture.Approve do
    def run(name, options), do: {:copied, name, options}
    def status(body), do: body
    def finding(name, text), do: [name, text]
  end
  """

  @row "Fixture.Approve Gatehouse.OpenSpec.Approve kept until the platform task lands " <>
         "# owner: @ana until: 2026-12-01 change: let-a-product-approve-through-the-platform-task\n"

  defp platform(dir) do
    root = Path.join(dir, "deps/platform")
    GitFixture.put!(root, "api.snapshot", "")
    GitFixture.put!(root, "lib/approve.ex", @original)
    root
  end

  @tag scenario: "platform/FR-264/S4"
  test "a known copy passes until its end date", %{tmp_dir: dir} do
    platform = platform(dir)
    root = Path.join(dir, "product")
    GitFixture.put!(root, "lib/fixture/approve.ex", @copy)
    GitFixture.put!(root, "copies.exemptions", @row)
    base = Copies.read(Path.join(root, "copies.exemptions"))

    assert Copies.findings(root, packages: [platform], base: base, today: ~D[2026-11-20]) == []

    late = Copies.findings(root, packages: [platform], base: base, today: ~D[2026-12-02])
    assert [row] = Enum.filter(late, &(&1.file == "copies.exemptions"))
    assert row.message =~ "row Fixture.Approve"
    assert row.message =~ "let-a-product-approve-through-the-platform-task"
    assert Enum.any?(late, &(&1.file == "lib/fixture/approve.ex"))
  end

  @tag scenario: "platform/FR-264/S5"
  test "a new copy cannot be exempted on the branch that adds it", %{tmp_dir: dir} do
    platform = platform(dir)
    root = Path.join(dir, "product")
    File.mkdir_p!(root)
    GitFixture.repo!(root, %{"lib/fixture/keep.ex" => "defmodule Fixture.Keep do\nend\n"})
    GitFixture.git!(root, ["checkout", "-q", "-b", "lane"])
    GitFixture.put!(root, "lib/fixture/approve.ex", @copy)
    GitFixture.put!(root, "copies.exemptions", @row)
    GitFixture.commit!(root, "copy with its exemption")

    found = Copies.findings(root, packages: [platform], today: ~D[2026-11-20])

    assert [row] = Enum.filter(found, &(&1.file == "copies.exemptions"))
    assert row.message =~ "row Fixture.Approve"
    assert row.message =~ "the base does not hold this row"
    assert row.message =~ "add an extension point instead"
  end

  test "a row the base holds passes on a later branch", %{tmp_dir: dir} do
    platform = platform(dir)
    root = Path.join(dir, "product")
    File.mkdir_p!(root)

    GitFixture.repo!(root, %{
      "lib/fixture/approve.ex" => @copy,
      "copies.exemptions" => @row
    })

    GitFixture.git!(root, ["checkout", "-q", "-b", "lane"])
    GitFixture.put!(root, "lib/fixture/other.ex", "defmodule Fixture.Other do\nend\n")
    GitFixture.commit!(root, "unrelated")

    assert Copies.findings(root, packages: [platform], today: ~D[2026-11-20]) == []
  end

  test "a row whose copy is gone fails", %{tmp_dir: dir} do
    platform = platform(dir)
    root = Path.join(dir, "product")
    GitFixture.put!(root, "lib/fixture/keep.ex", "defmodule Fixture.Keep do\nend\n")
    GitFixture.put!(root, "copies.exemptions", @row)
    base = Copies.read(Path.join(root, "copies.exemptions"))

    assert [row] = Copies.findings(root, packages: [platform], base: base, today: ~D[2026-11-20])
    assert row.message =~ "its copy is gone"
  end
end
