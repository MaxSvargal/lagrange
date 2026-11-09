defmodule Ops.Gates.UnlistedSandboxTest do
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @root Path.expand("../../..", __DIR__)
  @browser "packages/lagrange_browser/lib/lagrange_browser/browser_sandbox.ex"

  defp findings(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    SourceRules.findings(dir, "unlisted_sandbox")
  end

  defp module(body), do: "defmodule A do\n  def f(dir) do\n#{body}\n  end\nend\n"

  @tag scenario: "hosting/FR-001/S4"
  test "a listed sandbox built outside provisioning fails and names the line", %{tmp_dir: dir} do
    for body <- [
          ~S|%ExSandbox.Sandbox{id: 1, owner_ref: "o", template_ref: "img", workspace_path: dir}|,
          ~S|%Sandbox{id: 1, owner_ref: "o", template_ref: "img", listed: true}|
        ] do
      assert [%{file: "packages/p/lib/a.ex", line: 3}] =
               findings(dir, "packages/p/lib/a.ex", module(body)),
             body
    end
  end

  test "an unlisted build, a handle, a pattern and provisioning pass", %{tmp_dir: dir} do
    for {rel, body} <- [
          {"packages/p/lib/a.ex",
           ~S|%ExSandbox.Sandbox{id: 1, owner_ref: "o", template_ref: "img", listed: false}|},
          {"packages/p/lib/b.ex",
           ~S|%ExSandbox.Sandbox{id: nil, owner_ref: nil, template_ref: nil, mechanism_ref: dir}|},
          {"packages/p/lib/c.ex", ~S|match?(%ExSandbox.Sandbox{id: ^dir}, dir)|},
          {"packages/lagrange_hosting/lib/lagrange/hosting/provision.ex",
           ~S|%ExSandbox.Sandbox{id: 1, owner_ref: "o", template_ref: "img"}|}
        ] do
      assert findings(dir, rel, module(body)) == [], rel
      File.rm!(Path.join(dir, rel))
    end
  end

  test "the browser sandbox without listed: false fails", %{tmp_dir: dir} do
    source = File.read!(Path.join(@root, @browser))

    assert findings(dir, @browser, source) == []

    assert [%{file: @browser}] =
             findings(dir, @browser, String.replace(source, "listed: false", ""))
  end
end
