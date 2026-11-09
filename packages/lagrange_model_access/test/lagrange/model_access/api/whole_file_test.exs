defmodule Lagrange.ModelAccess.Api.WholeFileTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.ModelAccess.Api.Tools

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :product => Lagrange.Platform.Test.NamedProduct.named("Acme")
    })
  end

  defp call(name, input, dir), do: Tools.call(name, input, %{storage_path: dir, cwd: dir}, nil)

  defp large(dir) do
    path = Path.join(dir, "large.txt")
    File.write!(path, "needle\n" <> String.duplicate(String.duplicate("x", 99) <> "\n", 2000))
    path
  end

  @tag scenario: "model-access/FR-050/S5"
  test "an edit keeps every byte past the shell's cap", %{tmp_dir: dir} do
    path = large(dir)
    size = File.stat!(path).size

    assert {"edited " <> _, false} =
             call(
               "Edit",
               %{"file_path" => path, "old_string" => "needle", "new_string" => "pin"},
               dir
             )

    assert File.stat!(path).size == size - byte_size("needle") + byte_size("pin")
  end

  @tag subject: "model-access/FR-050/an-edit-refuses-a-file-over-the-limit"
  test "an edit refuses a file over the limit and leaves it alone", %{tmp_dir: dir} do
    path = Path.join(dir, "over.txt")
    body = "needle\n" <> :binary.copy("x", 10_000_001)
    File.write!(path, body)

    assert {message, true} =
             call(
               "Edit",
               %{"file_path" => path, "old_string" => "needle", "new_string" => "pin"},
               dir
             )

    assert message =~ "over 10000000 bytes"
    assert File.read!(path) == body
  end

  @tag subject: "model-access/FR-050/a-read-reaches-lines-past-the-cap"
  test "a read reaches lines past the shell's cap", %{tmp_dir: dir} do
    assert {"1900\t" <> _, false} =
             call("Read", %{"file_path" => large(dir), "offset" => 1900, "limit" => 1}, dir)
  end

  @tag subject: "model-access/FR-050/a-glob-sees-files-past-the-cap"
  test "a glob sees files past the shell's cap", %{tmp_dir: dir} do
    filler = String.duplicate("f", 60)
    for n <- 1..2000, do: File.touch!(Path.join(dir, "#{filler}#{n}.txt"))
    for n <- 1..20, do: File.touch!(Path.join(dir, "#{n}.keep"))

    assert {listing, false} = call("Glob", %{"pattern" => "*.keep", "path" => dir}, dir)
    assert listing |> String.split("\n") |> length() == 20
  end
end
