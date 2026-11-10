defmodule LagrangeBrowser.Render.Browser do
  @moduledoc """
  The real render engine: `render.mjs` in the platform's sandboxed Chromium
  (`LagrangeBrowser.BrowserSandbox`), over resources the platform prefetched.

  One call is one render directory:

      document.html      the designer's bytes, untouched
      resources.json     {url => {file, content_type, status}}   (Resources)
      resources/<sha256>
      options.json       {widths, scroll, reduced_motion}, when asked for
      shots/*.png        written by render.mjs
      render.json        shots, page heights, blocked requests, page errors

  and it is removed however the call ends.

  About 90 seconds from the moment the image exists: up to 25 seconds of
  prefetch (plus one per-resource timeout for the fetches already running),
  then the browser run gets whatever is left, never less than 20 seconds.

  That bound starts after the image exists: `BrowserSandbox.ensure_image/1`
  runs first, and a cold build on a Docker host takes about two minutes. A
  caller that cannot wait that long builds it ahead of time with `warm/0`.
  """
  @moduledoc tier: :public

  alias LagrangeBrowser.BrowserSandbox
  alias LagrangeBrowser.Render.Resources

  @owner_ref "platform:design-render"
  @budget_ms 90_000
  @prefetch_ms 25_000
  @min_render_ms 20_000
  @listed_in_note 5

  @doc "Whether this host can run the browser, right now."
  @spec available?() :: boolean()
  def available?, do: BrowserSandbox.available?()

  @doc "Builds the browser image if this host lacks it, so the first render does not wait."
  @spec warm() :: :ok | {:error, term()}
  def warm, do: BrowserSandbox.ensure_image()

  @doc """
  Screenshots of `html`: a desktop and a phone survey, or with `:widths`
  one viewport shot per width per `:scroll` position.

  Options: `:widths`, `:scroll`, `:reduced_motion`, `:survey` (the survey's
  desktop and phone widths), `:fetch` and `:destination` (passed to
  `Resources.prefetch/3`), `:mechanism` and `:run` (passed to
  `BrowserSandbox.open/2`), `:admission_wait_ms` (passed to it too, never past
  what is left of the budget), `:budget_ms`.
  """
  def capture(html, opts), do: in_sandbox(html, opts, &shots_of/3)

  @doc """
  `collectFacts` at each of `opts[:widths]`, in one page load. Options as
  `capture/2`'s.
  """
  def check(html, opts) do
    widths = Keyword.fetch!(opts, :widths)
    opts = Keyword.put(opts, :check, %{check: widths})

    in_sandbox(html, opts, fn dir, report, _prefetched ->
      with {:ok, facts} <- facts(dir, report, widths), do: {:ok, facts}
    end)
  end

  @doc "A PNG of each region (`%{width => [x, y, w, h]}`) at its width."
  def crops(html, regions, opts) do
    widths = Map.keys(regions)

    asked =
      Map.new(regions, fn {width, region} -> {Integer.to_string(width), region} end)

    opts = Keyword.put(opts, :check, %{check: widths, crops: asked})

    in_sandbox(html, opts, fn dir, report, _prefetched -> crop_files(dir, report, widths) end)
  end

  defp in_sandbox(html, opts, read) do
    with :ok <- check_available(),
         :ok <- BrowserSandbox.ensure_image(Keyword.get(opts, :run, &System.cmd/3)) do
      deadline = now() + Keyword.get(opts, :budget_ms, @budget_ms)
      dir = BrowserSandbox.workspace("lagrange-design-render")

      try do
        render(html, dir, deadline, opts, read)
      after
        File.rm_rf(dir)
      end
    end
  end

  defp check_available,
    do: if(available?(), do: :ok, else: {:error, :rendering_unavailable})

  defp render(html, dir, deadline, opts, read) do
    File.write!(Path.join(dir, "document.html"), html)
    write_options(dir, opts)

    prefetch_opts =
      opts
      |> Keyword.take([:fetch, :destination])
      |> Keyword.put(:budget_ms, min(@prefetch_ms, remaining(deadline)))

    {:ok, prefetched} = Resources.prefetch(html, dir, prefetch_opts)

    open_opts =
      opts
      |> Keyword.take([:mechanism, :run, :admission_wait_ms])
      |> Keyword.replace_lazy(:admission_wait_ms, &min(&1, remaining(deadline)))
      |> Keyword.put(:owner_ref, @owner_ref)

    with {:ok, session} <- BrowserSandbox.open(dir, open_opts) do
      try do
        timeout = max(remaining(deadline), @min_render_ms)

        with :ok <-
               BrowserSandbox.exec(
                 session,
                 BrowserSandbox.node("render.mjs", ["/workspace"]),
                 timeout
               )
               |> tag(:render_failed),
             {:ok, report} <- report(dir) do
          read.(dir, report, prefetched)
        end
      after
        # ⚠️ `close/2` removes the directory too, so everything read from it
        # is read above, inside the `try`.
        BrowserSandbox.close(session, "design render")
      end
    end
  end

  defp shots_of(dir, report, prefetched) do
    with {:ok, shots} <- shots(dir, report) do
      {:ok, shots, prefetched.notes ++ render_notes(report, prefetched.attempted),
       page_errors(report)}
    end
  end

  # ⚠️ As with shots: each file is found from a width the caller asked for,
  # never from a name in the report, and must be a regular file.
  defp facts(dir, %{"facts" => measured}, widths) when is_list(measured) do
    widths
    |> Enum.filter(&(&1 in measured))
    |> Enum.reduce_while({:ok, %{}}, fn width, {:ok, acc} ->
      with {:ok, json} <- regular(Path.join([dir, "facts", "#{width}.json"])),
           {:ok, %{} = facts} <- Jason.decode(json) do
        {:cont, {:ok, Map.put(acc, width, facts)}}
      else
        _unreadable -> {:halt, {:error, {:render_wrote_no_facts, width}}}
      end
    end)
    |> case do
      {:ok, facts} when map_size(facts) == length(widths) -> {:ok, facts}
      {:ok, _partial} -> {:error, :render_wrote_no_facts}
      error -> error
    end
  end

  defp facts(_dir, _report, _widths), do: {:error, :render_wrote_no_facts}

  defp crop_files(dir, %{"crops" => cropped}, widths) when is_list(cropped) do
    widths
    |> Enum.filter(&(&1 in cropped))
    |> Enum.reduce_while({:ok, %{}}, fn width, {:ok, acc} ->
      case regular(Path.join([dir, "facts", "crop-#{width}.png"])) do
        {:ok, png} -> {:cont, {:ok, Map.put(acc, width, png)}}
        {:error, _reason} -> {:halt, {:error, {:render_wrote_no_crop, width}}}
      end
    end)
  end

  defp crop_files(_dir, _report, _widths), do: {:error, :render_wrote_no_crop}

  defp regular(path) do
    case File.lstat(path) do
      {:ok, %File.Stat{type: :regular}} -> File.read(path)
      {:ok, %File.Stat{type: type}} -> {:error, type}
      error -> error
    end
  end

  defp write_options(dir, opts) do
    cond do
      check = opts[:check] ->
        File.write!(Path.join(dir, "options.json"), Jason.encode!(check))

      widths = opts[:widths] ->
        File.write!(
          Path.join(dir, "options.json"),
          Jason.encode!(%{
            widths: widths,
            scroll: Keyword.get(opts, :scroll, [0.0]),
            reduced_motion: Keyword.get(opts, :reduced_motion, false) == true
          })
        )

      survey = opts[:survey] ->
        File.write!(Path.join(dir, "options.json"), Jason.encode!(%{survey: survey}))

      true ->
        :ok
    end
  end

  defp tag(:ok, _label), do: :ok
  defp tag({:error, reason}, label), do: {:error, {label, reason}}

  defp report(dir) do
    with {:ok, json} <- File.read(Path.join(dir, "render.json")),
         {:ok, report} <- Jason.decode(json) do
      {:ok, report}
    else
      {:error, reason} -> {:error, {:render_wrote_no_report, reason}}
    end
  end

  defp shots(dir, %{"shots" => [_ | _] = shots}) do
    shots
    |> Enum.reduce_while([], fn shot, acc ->
      case read_shot(dir, shot) do
        {:ok, read} -> {:cont, [read | acc]}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:error, reason} -> {:error, reason}
      acc -> {:ok, Enum.reverse(acc)}
    end
  end

  defp shots(_dir, _report), do: {:error, :render_wrote_no_shots}

  # ⚠️ Find the file from the NAME, checked against the names `render.mjs`
  # writes, never from a path in `render.json`: the report comes from the box
  # that ran untrusted scripts. The shot must also be a regular file, not a link.
  defp read_shot(dir, %{"name" => name, "width" => width, "height" => height} = shot)
       when is_integer(width) and is_integer(height) do
    path = Path.join([dir, "shots", name])

    with viewport when is_binary(viewport) <- shot_viewport(name),
         {:ok, %File.Stat{type: :regular}} <- File.lstat(path),
         {:ok, png} <- File.read(path) do
      {:ok,
       %{
         name: name,
         viewport: viewport(viewport),
         width: width,
         height: height,
         scroll: scroll(shot["scroll"]),
         png: png
       }}
    else
      nil -> {:error, {:render_wrote_unexpected_shot, name}}
      {:ok, %File.Stat{type: type}} -> {:error, {:render_wrote_no_shot, name, type}}
      {:error, reason} -> {:error, {:render_wrote_no_shot, name, reason}}
    end
  end

  defp read_shot(_dir, shot), do: {:error, {:render_wrote_unexpected_shot, shot}}

  # The viewport comes from the name, never the report: `desktop-2.png` names
  # it, and `w390-s50.png` is a phone because 390 is under 768.
  defp shot_viewport(name) do
    case Regex.run(
           ~r/\A(?:(desktop|mobile)-[1-9]|w([1-9][0-9]{2,3})-s(?:100|[1-9]?[0-9]))\.png\z/,
           name
         ) do
      [_, viewport] -> viewport
      [_, "", width] -> if String.to_integer(width) < 768, do: "mobile", else: "desktop"
      nil -> nil
    end
  end

  defp scroll(fraction) when is_number(fraction),
    do: fraction |> max(0) |> min(1) |> Kernel.*(1.0)

  defp scroll(_fraction), do: 0.0

  defp viewport("desktop"), do: :desktop
  defp viewport("mobile"), do: :mobile

  @doc false
  # Public so the wording is testable without a browser. The designer reads
  # these; each says what differs between the shots and the page a person sees.
  #
  # `attempted` is what the prefetch already tried: a URL it could not fetch is
  # also one the browser was refused, and the prefetch's note says why.
  @spec render_notes(map(), MapSet.t(String.t())) :: [String.t()]
  def render_notes(report, attempted \\ MapSet.new()) do
    heights =
      for viewport <- ["desktop", "mobile"],
          %{"height" => height, "sliced" => sliced} <- [get_in(report, ["pages", viewport])],
          height > sliced do
        "the #{viewport} page is #{height}px tall; its slices cover the first #{sliced}px"
      end

    blocked =
      case Enum.reject(Map.get(report, "blocked", []), &MapSet.member?(attempted, &1)) do
        [] ->
          []

        urls ->
          listed = urls |> Enum.take(@listed_in_note) |> Enum.join("; ")
          more = length(urls) - @listed_in_note
          tail = if more > 0, do: "; and #{more} more", else: ""

          subject =
            if length(urls) == 1,
              do: "1 request the page made while running was",
              else: "#{length(urls)} requests the page made while running were"

          [
            subject <>
              " not in its markup, so the renderer (which has no network) blocked it: " <>
              listed <> tail
          ]
      end

    errors =
      case Map.get(report, "errors", []) do
        [] -> []
        messages -> ["the page raised script errors: " <> Enum.join(messages, " | ")]
      end

    heights ++ blocked ++ errors
  end

  # The same errors the note above names, as a list the caller records.
  defp page_errors(report),
    do: report |> Map.get("errors", []) |> List.wrap() |> Enum.filter(&is_binary/1)

  defp remaining(deadline), do: max(deadline - now(), 0)
  defp now, do: System.monotonic_time(:millisecond)
end
