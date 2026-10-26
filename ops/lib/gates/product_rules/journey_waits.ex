defmodule Ops.Gates.ProductRules.JourneyWaits do
  @moduledoc """
  A journey waits in the page, not in a host loop (`verification/FR-063`). The
  browser journey files and the support they `Code.require_file` hold no
  `Eventually` poll and no monotonic-deadline recursion; the allowed files are
  the ones that still wait on something the page cannot report, and the list
  only shrinks.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [files: 2, rule: 2]

  @journeys "apps/axonn_web/test/axonn_web/browser/*_test.exs"
  @poll ~r/\bEventually\.\w+[!?]?\(|(?<![.\w:])(?:holds\?|value!|eventually|wait_until)\(/
  @deadline ~r/System\.monotonic_time\([^)]*\)\s*[-+<>]|[-<>]\s*System\.monotonic_time\(/
  @require ~r/Code\.require_file\(\s*"([^"]+)"/
  @message "polls from the host; wait in the page with AxonnWeb.BrowserCase.await_page/4 (or FrameProbe.await!/4 inside a design frame), or on an event"

  @allowed %{
    "apps/axonn_web/test/axonn_web/browser/live_cli_test.exs" => "waits on a real model run",
    "apps/axonn_web/test/axonn_web/browser/front_door_test.exs" => "waits on server-side state",
    "apps/axonn_web/test/axonn_web/browser/design_frame_test.exs" => "waits on server-side state",
    "apps/axonn_web/test/axonn_web/browser/transcript_test.exs" => "waits on server-side state",
    "apps/axonn_web/test/axonn_web/browser/canvas_editor_test.exs" =>
      "waits on the host's own bridge state",
    "apps/axonn_web/test/promoted/build_a_native_canvas_editor/support/canvas.ex" =>
      "locates frames and the bridge",
    "apps/axonn_web/test/promoted/place_images_in_the_editor/support/images.ex" =>
      "waits on server-side state",
    "apps/axonn_web/test/promoted/support/canvas_pointer.ex" => "waits on pointer geometry",
    "apps/axonn_web/test/promoted/support/tailwind_design.ex" => "waits on server-side state",
    "apps/axonn_web/test/promoted/support/widths.ex" => "waits on layout"
  }

  @impl true
  def rules do
    [rule("journey_waits", &check/1)]
  end

  defp check(root) do
    for rel <- scanned(root) -- Map.keys(@allowed),
        line = first_wait(Path.join(root, rel)),
        do: %{file: rel, line: line, message: @message}
  end

  defp scanned(root) do
    journeys = files(root, @journeys)

    supports =
      for rel <- journeys,
          [_, target] <- Regex.scan(@require, File.read!(Path.join(root, rel))),
          resolved =
            rel
            |> Path.dirname()
            |> Path.join(target)
            |> Path.expand("/")
            |> Path.relative_to("/"),
          File.regular?(Path.join(root, resolved)),
          do: resolved

    Enum.uniq(journeys ++ supports)
  end

  defp first_wait(path) do
    path
    |> File.read!()
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.find_value(fn {text, number} ->
      code = text |> String.trim_leading()

      if !String.starts_with?(code, "#") and
           (Regex.match?(@poll, text) or Regex.match?(@deadline, text)),
         do: number
    end)
  end
end
