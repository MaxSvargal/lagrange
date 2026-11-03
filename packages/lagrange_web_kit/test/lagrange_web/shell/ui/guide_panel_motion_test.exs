defmodule LagrangeWeb.Shell.UI.GuidePanelMotionTest do
  @moduledoc """
  The `.GuidePanel` hook in headless Chromium, over a region whose column
  slides on a `translate` transition and never resizes (`web-shell/FR-412`).
  """
  # reads-style: the hook's whole job is the region's rect, which only a laid-out page has
  use ExUnit.Case, async: true

  @moduletag :playwright

  @hook inspect(LagrangeWeb.Shell.UI.GuidePanel)
  @driver Path.expand("../../../support/evaluate_in_chromium.mjs", __DIR__)

  @page ~S"""
  <!doctype html>
  <meta charset="utf-8">
  <style>
    body { margin: 0 }
    #column { position: absolute; left: 300px; top: 40px; transition: translate 280ms ease-out }
    #column[data-slid] { translate: -250px 0 }
    #canvas { width: 300.4px; height: 400px }
    #panel {
      position: fixed; inset: auto; margin: 0; border: 0; padding: 0; height: 80px;
      left: var(--guide-region-left, 0px); top: var(--guide-region-top, 0px);
      width: min(320px, var(--guide-region-width, 100vw));
    }
    #panel[data-sheet] { width: var(--guide-region-width, 100vw) }
  </style>
  <div id="column"><div id="canvas"></div></div>
  <div id="panel" popover="manual" data-region="canvas" data-kind="build"></div>
  <script type="module">
    let settle
    window.outcome = new Promise((resolve) => (settle = resolve))
    const frame = () => new Promise(requestAnimationFrame)
    const [column, canvas, panel] = ["column", "canvas", "panel"].map((id) => document.getElementById(id))
    const { default: GuidePanel } = await import("HOOK")
    const hook = Object.assign(Object.create(GuidePanel), { el: panel })

    hook.mounted()
    await frame()

    const sheet = [panel.hasAttribute("data-sheet")]
    let sampling = true
    const sample = () => {
      if (!sampling) return
      sheet.push(panel.hasAttribute("data-sheet"))
      requestAnimationFrame(sample)
    }
    column.toggleAttribute("data-slid", true)
    getComputedStyle(column).translate
    requestAnimationFrame(sample)
    await Promise.all(document.getAnimations().map((animation) => animation.finished))
    await frame()
    await frame()
    sampling = false

    settle({ region: canvas.getBoundingClientRect().toJSON(), panel: panel.getBoundingClientRect().toJSON(), sheet })
  </script>
  """

  @tag :tmp_dir
  @tag scenario: "web-shell/FR-412/S1"
  @tag subject: "web-shell/FR-412/S1/the-panel-follows-its-region-when-an"
  test "the panel follows its region when an ancestor slides without resizing", %{
    tmp_dir: tmp_dir
  } do
    %{"region" => region, "panel" => panel, "sheet" => sheet} = open(tmp_dir)

    assert region["left"] < 100, "the column slid: #{inspect(region)}"
    assert length(sheet) > 5, "frames were sampled through the slide: #{inspect(sheet)}"

    for {low, high} <- [{"left", "right"}, {"top", "bottom"}] do
      assert panel[low] >= region[low] - 0.5 and panel[high] <= region[high] + 0.5,
             "panel #{inspect(panel)} lies inside region #{inspect(region)} along #{low}"
    end

    assert Enum.all?(sheet), "data-sheet held on every frame of the slide: #{inspect(sheet)}"
  end

  defp open(tmp_dir) do
    node = System.find_executable("node") || flunk("node is not on PATH")
    page = Path.join(tmp_dir, "guide_panel.html")
    File.write!(page, String.replace(@page, "HOOK", "data:text/javascript;base64," <> hook()))

    {output, status} =
      System.cmd(node, [@driver, chromium(), page, Path.join(tmp_dir, "profile")],
        stderr_to_stdout: true
      )

    assert status == 0, output
    JSON.decode!(output)
  end

  defp hook do
    [script] =
      Path.wildcard(
        Path.join([
          Mix.Project.build_path(),
          "phoenix-colocated",
          "lagrange_web_kit",
          @hook,
          "*.js"
        ])
      )

    script |> File.read!() |> Base.encode64()
  end

  defp chromium, do: LagrangeWebKit.Chromium.path() || flunk("no headless Chromium found")
end
