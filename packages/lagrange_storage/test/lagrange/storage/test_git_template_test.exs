defmodule Lagrange.Storage.TestGitTemplateTest do
  @moduledoc "`TestGitTemplate.copy!/2` over a workspace already holding its objects (`testing/FR-052`)."
  use ExUnit.Case, async: true

  alias Lagrange.Storage.TestGitTemplate

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Lagrange.Storage.TestGitTemplate/copy-over-read-only-objects"
  test "a copy lands over read-only files the destination already holds", %{tmp_dir: dir} do
    template = Path.join(dir, "template")
    dest = Path.join(dir, "dest")

    for root <- [template, dest] do
      object = Path.join(root, ".git/objects/95/object")
      File.mkdir_p!(Path.dirname(object))
      File.write!(object, "template")
      File.chmod!(object, 0o444)
    end

    File.write!(Path.join(template, "file"), "seeded")

    assert TestGitTemplate.copy!(template, dest) == dest
    assert File.read!(Path.join(dest, "file")) == "seeded"
    assert File.read!(Path.join(dest, ".git/objects/95/object")) == "template"
  end
end
