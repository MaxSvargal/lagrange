defmodule LagrangeSite.LinksTest do
  @moduledoc """
  The oracles of `plan-the-design-run` 1.3 the contract graders do not reach:
  a failure is an entry, a collision gets a hash, names stay within 80
  characters, and each URL is fetched once.
  """
  use ExUnit.Case, async: true

  @moduletag :capture_log

  alias LagrangeSite.Links

  @public {93, 184, 216, 34}

  defp net(pages) do
    test = self()

    [
      supervisor: LagrangeSite.TestTasks,
      destination: LagrangeSite.TestPolicy,
      resolver: fn _host -> {:ok, [@public]} end,
      transport: fn %{url: url} ->
        send(test, {:requested, url})

        case Map.fetch(pages, url) do
          {:ok, {status, body}} -> {:ok, %{status: status, headers: %{}, body: body}}
          {:ok, body} -> {:ok, %{status: 200, headers: %{}, body: body}}
          :error -> {:ok, %{status: 404, headers: %{}, body: "not found"}}
        end
      end
    ]
  end

  @tag :tmp_dir
  @tag subject: "LagrangeSite.Links.fetch_all/2/page-becomes-readable-text-under"
  test "a page becomes readable text under source/, and a 404 an entry with a reason (design/FR-201)",
       %{tmp_dir: dir} do
    menu = "https://www.roastery.example/menu"
    gone = "https://www.roastery.example/gone"

    html = """
    <html><head><title>Menu</title><script>track()</script></head>
    <body><h2>Coffee</h2><ul><li>Espresso 3.00</li></ul></body></html>
    """

    assert {:ok, [written, failed]} =
             Links.fetch_all(
               [%{url: menu, kind: :content}, gone, %{"url" => menu, "kind" => "reference"}],
               net(%{menu => html}) ++ [into: dir]
             )

    assert written.path == "source/roastery-example-menu.md"
    assert written.title == "Menu"
    body = File.read!(written.file)
    assert body =~ "## Coffee"
    assert body =~ "- Espresso 3.00"
    refute body =~ "track()"

    assert %{url: ^gone, reason: {:status, 404}} = failed
    refute Map.has_key?(failed, :path)

    assert_received {:requested, ^menu}
    refute_received {:requested, ^menu}
  end

  @tag subject: "LagrangeSite.Links.fetch_all/2/without-into-nothing-written-entry"
  test "without into: nothing is written and the entry carries the text (design/FR-201)" do
    url = "https://plain.example/notes.txt"
    assert {:ok, [entry]} = Links.fetch_all([url], net(%{url => "  plain notes  "}))
    assert entry.text == "plain notes\n"
    assert entry.file == nil
  end

  @tag subject: "LagrangeSite.Links.file_name/1"
  test "names: host and path, at most 80 characters, a hash on collision (design/FR-201)" do
    assert Links.file_name("https://www.a.example/") == "a-example.md"
    assert Links.file_name("https://a.example/Our Story/") == "a-example-our-story.md"

    long = Links.file_name("https://a.example/" <> String.duplicate("segment/", 30))
    assert String.length(long) <= 80

    taken = MapSet.new(["a-example-x.md"])
    collided = Links.file_name("https://a.example/x?page=2", taken)
    assert collided =~ ~r/^a-example-x-[0-9a-f]{6}\.md$/

    longer = Links.file_name("https://a.example/" <> String.duplicate("segment/", 30))

    assert String.length(
             Links.file_name(
               "https://a.example/#{String.duplicate("segment/", 30)}?b",
               MapSet.new([longer])
             )
           ) <= 80
  end
end
