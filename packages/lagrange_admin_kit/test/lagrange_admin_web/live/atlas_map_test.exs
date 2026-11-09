defmodule LagrangeAdminWeb.AtlasLive.MapTest do
  @moduledoc "The map's findings and its diagram hook (`admin-console/FR-036`, `admin-console/FR-037`)."
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias LagrangeAdminWeb.AtlasLive.Map, as: AtlasMap

  defp finding(kind, severity, message),
    do: %{
      kind: kind,
      severity: severity,
      node: nil,
      subject: "x",
      message: message,
      remedy: "Fix #{kind}."
    }

  defp attribute(html, selector, name),
    do:
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(selector)
      |> LazyHTML.attribute(name)
      |> hd()

  @tag subject: "LagrangeAdminWeb.AtlasLive.Map/admin-console-fr-036-s1-findings-grouped"
  test "admin-console/FR-036/S1 findings grouped by severity under a count badge" do
    html =
      render_component(&AtlasMap.findings/1,
        findings: [
          finding(:unmet, :error, "coder reads nothing."),
          finding(:unconsumed, :warning, "brief.x is read by nobody."),
          finding(:clamped, :info, "coder's tier is lowered.")
        ]
      )

    assert attribute(html, "#findings-count", "data-count") == "3"
    assert attribute(html, "#findings-count", "class") =~ "badge-error"

    for severity <- ~w(error warning info) do
      group = html |> LazyHTML.from_fragment() |> LazyHTML.query("[data-severity=#{severity}]")
      assert LazyHTML.text(group) =~ "Fix "
    end
  end

  @harness """
  const [hookPath, module] = process.argv.slice(2)
  const {default: hook} = await import(hookPath)
  const part = () => ({innerHTML: "", hidden: true, textContent: "", attrs: {}, setAttribute(k, v) { this.attrs[k] = v }})
  const canvas = part(), error = part(), details = part()
  const parts = {"[data-canvas]": canvas, "[data-error]": error, "details": details}
  const el = {id: "atlas-detailed", dataset: {source: "flowchart LR\\n  a --> b", module}, querySelector: s => parts[s]}
  const ctx = Object.assign(Object.create(hook), {el})
  await ctx.draw()
  console.log(JSON.stringify({hidden: error.hidden, text: error.textContent, open: "open" in details.attrs, svg: canvas.innerHTML}))
  """

  defp hook_path do
    dir = Path.join([Mix.Project.build_path(), "phoenix-colocated", "lagrange_admin_kit"])
    index = File.read!(Path.join(dir, "index.js"))

    [_all, file] =
      Regex.run(
        ~r/from "\.\/([^"]+)";\s*\w+\["LagrangeAdminWeb\.AtlasLive\.Map\.Mermaid"\]/,
        index
      )

    Path.join(dir, file)
  end

  defp run_hook(tmp_dir, module) do
    harness = Path.join(tmp_dir, "mermaid_hook.mjs")

    File.write!(harness, @harness)
    {out, 0} = System.cmd("node", ["--no-warnings", harness, hook_path(), module])
    out |> String.split("\n") |> Enum.find(&String.starts_with?(&1, "{")) |> Jason.decode!()
  end

  @tag subject: "LagrangeAdminWeb.AtlasLive.Map/admin-console-fr-037-s3-the-hook"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "admin-console/FR-037/S3 the hook says what failed and points at the source", %{
    tmp_dir: tmp_dir
  } do
    missing = run_hook(tmp_dir, "file:///nonexistent/mermaid.js")
    assert %{"hidden" => false, "open" => true, "svg" => ""} = missing
    assert missing["text"] =~ "Loading the Mermaid bundle (file:///nonexistent/mermaid.js) failed"
    assert missing["text"] =~ "The Mermaid source below is the fallback."

    broken =
      run_hook(
        tmp_dir,
        "data:text/javascript,export default {render: async () => { throw new Error('bad graph') }}"
      )

    assert broken["text"] =~ "Drawing the diagram failed: bad graph"

    drawn =
      run_hook(
        tmp_dir,
        "data:text/javascript,export default {render: async () => ({svg: '<svg></svg>'})}"
      )

    assert %{"hidden" => true, "text" => "", "svg" => "<svg></svg>"} = drawn
  end
end
