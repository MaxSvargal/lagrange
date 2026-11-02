defmodule LagrangeBrowser.Render.BrowserTest do
  @moduledoc """
  `LagrangeBrowser.Render.Browser`: the answer on a host with no browser, the
  notes it writes from the engine's report, and one real render in the
  sandboxed browser.
  """
  use ExUnit.Case, async: true

  alias LagrangeBrowser.Render.Browser

  @png_magic <<0x89, "PNG", 0x0D, 0x0A, 0x1A, 0x0A>>

  defmodule PublicDns do
    @moduledoc "`LagrangeBrowser.TestPolicy` over the host's resolver."
    def resolve(url, opts),
      do: LagrangeBrowser.TestPolicy.resolve(url, Keyword.put(opts, :resolver, &lookup/1))

    defp lookup(host), do: :inet.getaddrs(String.to_charlist(host), :inet)
  end

  describe "available?/0" do
    @tag subject: "LagrangeBrowser.Render.Browser.available?/0"
    test "the browser engine on a host with no browser answers an error" do
      if Browser.available?() do
        :ok
      else
        assert {:error, :rendering_unavailable} = Browser.check("<p>x</p>", widths: [360])
      end
    end
  end

  describe "render_notes/2" do
    @tag subject: "LagrangeBrowser.Render.Browser.render_notes/1"
    test "says when the page is taller than its slices, and nothing when it is not" do
      report = %{
        "pages" => %{
          "desktop" => %{"height" => 7400, "sliced" => 3600},
          "mobile" => %{"height" => 1200, "sliced" => 1688}
        }
      }

      assert Browser.render_notes(report) == [
               "the desktop page is 7400px tall; its slices cover the first 3600px"
             ]
    end

    @tag subject: "LagrangeBrowser.Render.Browser.render_notes/2"
    test "blocked run-time requests are listed, except those the prefetch already explained" do
      report = %{
        "blocked" => ["https://api.test/data.json", "https://img.test/refused.png"],
        "errors" => ["desktop: boom"]
      }

      assert [blocked, errors] =
               Browser.render_notes(report, MapSet.new(["https://img.test/refused.png"]))

      assert blocked =~ "1 request the page made while running was not in its markup"
      assert blocked =~ "https://api.test/data.json"
      refute blocked =~ "refused.png"
      assert errors == "the page raised script errors: desktop: boom"
    end
  end

  describe "the real engine" do
    @describetag :integration_docker
    @describetag timeout: :timer.minutes(90)

    # A web font and a remote image, so the run proves the prefetch reached
    # the sandbox that has no network: without it the font falls back and the
    # image is a broken-image box, and the notes say so.
    @document """
    <!doctype html>
    <html><head>
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Inter:wght@400;700&display=swap">
      <style>
        body { margin: 0; font-family: Inter, sans-serif }
        header { position: sticky; top: 0; background: #111; color: #fff; padding: 16px }
        section { height: 1200px; padding: 32px }
        .reveal { opacity: 0; transition: opacity 2s }
        .reveal.in { opacity: 1 }
      </style>
    </head><body>
      <header>Render check</header>
      <section><h1>Hello</h1>
        <img src="https://www.gstatic.com/images/branding/product/2x/chrome_48dp.png" width="96">
      </section>
      <section class="reveal">revealed</section>
      <script>
        new IntersectionObserver((es) => es.forEach((e) => e.isIntersecting && e.target.classList.add("in")))
          .observe(document.querySelector(".reveal"));
      </script>
    </body></html>
    """

    @tag :network
    @tag subject: "LagrangeBrowser.Render.Browser.capture/2"
    test "captures desktop and mobile slices of a document with a web font and a remote image" do
      {elapsed, result} =
        Gatehouse.HeavyRun.turn("browser render", fn ->
          :timer.tc(fn -> Browser.capture(@document, destination: PublicDns) end)
        end)

      assert {:ok, shots, notes, _errors} = result

      IO.puts("real render: #{div(elapsed, 1000)} ms, notes: #{inspect(notes)}")

      assert Enum.map(shots, & &1.name) == [
               "desktop-1.png",
               "desktop-2.png",
               "desktop-3.png",
               "mobile-1.png",
               "mobile-2.png",
               "mobile-3.png"
             ]

      for shot <- shots do
        assert <<@png_magic, _::32, "IHDR", width::32, height::32, _::binary>> = shot.png
        assert {width, height} == {shot.width, shot.height}
      end

      refute Enum.any?(notes, &(&1 =~ "could not be fetched")), inspect(notes)
    end
  end
end
