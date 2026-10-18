defmodule Axonn.Assets.AcceptedBytesDecidedFromContentTest do
  @moduledoc """
  Contract scenario `assets/store-project-assets/S3` — `assets/FR-002`.

  What the platform accepts is decided by reading the bytes, and by nothing the
  client said about them.

  ## Driven through the accept path, not through the sniffer

  `Axonn.Storage.Content.media_type/1` takes only a binary, so a test calling it
  directly has no filename to be misled by. The claim is about a *code path*:
  the name travels alongside the bytes to the store and influences nothing, and
  a claim about a path is graded on that path (Principle IX).

  So every test goes through `Axonn.Assets.store_upload/4` with a filename that
  contradicts the bytes. mutant: consult `Path.extname/1` anywhere between the
  caller and the row -> red here, green in a sniffer unit test.

  ## The declared content type is graded by its absence from the signature

  An upload's `Content-Type` header stops at the HTTP boundary; nothing carries
  it inward. That absence is asserted by reflection over the function's arity,
  so adding the parameter fails here.
  """
  use Axonn.Platform.DataCase, async: true

  # ⚠️ A moduletag, not a per-test tag: under `--only scenario:<id>` an
  # untagged test does not run, so a tag on one test would grade that test and
  # report the whole scenario green.

  alias Axonn.Assets
  alias Axonn.Storage.Content
  alias Axonn.Platform.TestSupport.Generators

  @png <<0x89, "PNG\r\n", 0x1A, "\n", 0, 0, 0, 13, "IHDR", 0, 0, 1, 0>>
  @jpeg <<0xFF, 0xD8, 0xFF, 0xE0, 0, 16, "JFIF", 0>>
  @gif <<"GIF89a", 1, 0, 1, 0, 0x80>>
  @webp <<"RIFF", 26, 0, 0, 0, "WEBPVP8 ">>
  @pdf <<"%PDF-1.7\n1 0 obj\n">>

  # A Mach-O header: not text, and not one of the five formats above.
  @executable <<0xCF, 0xFA, 0xED, 0xFE, 7, 0, 0, 1, 3, 0, 0, 0>>

  # Valid UTF-8 and syntactically JavaScript. Accepted as `text/plain` on
  # purpose -- see the test that says so.
  @script "#!/usr/bin/env node\nrequire('child_process').exec('id')\n"

  @svg ~s(<?xml version="1.0"?>\n<svg xmlns="http://www.w3.org/2000/svg"><script/></svg>)

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {:ok, scope} = Axonn.Scope.for_tenant(tenant.id)
    project = Axonn.Platform.TestSupport.Projects.project(owner_ref: tenant.id, name: "content-oracle")

    %{scope: scope, project: project, store: start_store()}
  end

  describe "a file whose name contradicts its bytes" do
    # The pairs are chosen so the name is not merely unhelpful but actively
    # wrong: each names a type the platform ALSO accepts, so a filename-driven
    # implementation would succeed with the wrong `media_type` rather than fail
    # visibly. `image/png` from `notes.txt` is the difference.
    mismatches = [
      {"a PNG called notes.txt", "notes.txt", :png, "image/png"},
      {"a JPEG called document.pdf", "document.pdf", :jpeg, "image/jpeg"},
      {"a GIF called photo.png", "photo.png", :gif, "image/gif"},
      {"a WebP called archive.txt", "archive.txt", :webp, "image/webp"},
      {"a PDF called cover.jpg", "cover.jpg", :pdf, "application/pdf"},
      {"a text file called logo.png", "logo.png", :script, "text/plain"},
      {"a PNG with no extension at all", "screenshot", :png, "image/png"}
    ]

    for {label, filename, key, expected} <- mismatches do
      @filename filename
      @key key
      @expected expected

      @tag subject: "Axonn.Assets/stored-bytes/#{label}"
      test "is stored as what the bytes are: #{label}", ctx do
        bytes = fixture(@key)

        assert {:ok, asset} =
                 Assets.store_upload(ctx.project.id, @filename, bytes,
                   scope: ctx.scope,
                   transport: ctx.store.transport
                 )

        assert asset.media_type == @expected

        # The name is RETAINED -- it is what a person calls the file -- and it
        # is retained without being believed. Both halves matter: a version
        # that dropped the filename would pass a media-type assertion alone.
        assert asset.filename == @filename

        # ⚠️ And the store was told the derived type too. A row that says
        # `image/png` over an object served as `text/plain` is the same defect
        # one layer down, and `assets/FR-008` depends on them agreeing.
        assert %{content_type: @expected} = fetch(ctx.store, asset.key)
      end
    end
  end

  describe "a file the platform will not accept" do
    @tag subject: "Axonn.Assets/refused-however-plausibly-named"
    test "is refused however plausibly it is named", ctx do
      for filename <- ["logo.png", "photo.jpeg", "brief.md", "report.pdf", "data"] do
        assert {:error, {:unsupported_content, :unrecognised}} =
                 Assets.store_upload(ctx.project.id, filename, @executable,
                   scope: ctx.scope,
                   transport: ctx.store.transport
                 )
      end

      # Neither a row nor an object, for any of them.
      assert Assets.list_assets!(scope: ctx.scope) == []
      assert writes(ctx.store) == []
    end

    @tag subject: "Axonn.Assets/svg-refused-name-whatever-file"
    test "an SVG is refused by its own name, whatever the file is called", ctx do
      for filename <- ["logo.svg", "mark.png", "mark.txt", "mark"] do
        assert {:error, {:unsupported_content, :svg}} =
                 Assets.store_upload(ctx.project.id, filename, @svg,
                   scope: ctx.scope,
                   transport: ctx.store.transport
                 )
      end

      # ⚠️ The refusal says SVG rather than "unrecognised". An SVG is valid
      # UTF-8 and would otherwise be ACCEPTED as text; that it is named is the
      # difference between a support ticket and a silent script upload.
      assert Assets.list_assets!(scope: ctx.scope) == []
    end

    @tag subject: "Axonn.Assets/empty-file-refused-name-rather"
    test "an empty file is refused by its own name rather than sniffed", ctx do
      assert {:error, {:unsupported_content, :empty}} =
               Assets.store_upload(ctx.project.id, "photo.png", "",
                 scope: ctx.scope,
                 transport: ctx.store.transport
               )
    end

    # ⚠️ Truncated, not malformed. A header shorter than the pattern that
    # identifies it is the input that turns a `binary_part/3`-shaped sniffer
    # into a crash on the path whose whole job is to answer.
    @tag subject: "Axonn.Assets/truncated-header-refused-rather-crashed"
    test "a truncated header is refused rather than crashed on", ctx do
      for length <- 1..7 do
        truncated = binary_part(@png, 0, length)

        assert {:error, {:unsupported_content, _}} =
                 Assets.store_upload(ctx.project.id, "photo.png", truncated,
                   scope: ctx.scope,
                   transport: ctx.store.transport
                 )
      end
    end
  end

  describe "an accepted text file that is also source code" do
    # This is a recorded decision, not an oversight, and it is asserted so that
    # changing it is a deliberate act. Refusing text here would forbid the
    # Markdown brief the capability exists to carry, and would still not make
    # serving safe -- what stops it executing is `assets/FR-008`, enforced
    # where the bytes are served.
    @tag subject: "Axonn.Assets/stored-text-plain-safety-fr"
    test "is stored as text/plain, and the safety is FR-008's job", ctx do
      assert {:ok, asset} =
               Assets.store_upload(ctx.project.id, "exploit.js", @script,
                 scope: ctx.scope,
                 transport: ctx.store.transport
               )

      assert asset.media_type == "text/plain"

      # ⚠️ That serving it is safe is NOT graded here and must not be asserted
      # here. `AxonnWeb.AssetController` lives in the other application, which
      # this one does not depend on; the headers over these bytes --
      # `nosniff` and `attachment` for everything outside the render-inline set
      # -- are graded by `assets/store-project-assets/S1`, in `axonn_web`.
    end
  end

  describe "the decision's inputs" do
    # ⚠️ Reflection, because the claim is about a SIGNATURE. There is no
    # filename parameter and no declared-content-type parameter on the function
    # that decides, so no caller can supply either -- and a test that merely
    # passed a wrong name would keep passing after such a parameter appeared.
    @tag subject: "Axonn.Assets/sniffer-takes-bytes-nothing-else"
    test "the sniffer takes the bytes and nothing else" do
      assert Content.__info__(:functions)[:media_type] == 1
      refute Keyword.has_key?(Content.__info__(:functions), :media_type_for)
    end

    @tag subject: "Axonn.Assets/accepted-set-sniffer-second-copy"
    test "the accepted set is the sniffer's own, not a second copy", ctx do
      accepted = Content.accepted()

      # Every accepted type is reachable through the accept path, so the
      # exported set is what the platform actually stores rather than an
      # optimistic list a view renders.
      stored =
        for {key, _} <- [png: @png, jpeg: @jpeg, gif: @gif, webp: @webp, pdf: @pdf, text: @script] do
          {:ok, asset} =
            Assets.store_upload(ctx.project.id, "file-#{key}", fixture(key),
              scope: ctx.scope,
              transport: ctx.store.transport
            )

          asset.media_type
        end

      assert Enum.sort(stored) == Enum.sort(accepted)
    end
  end

  defp fixture(:png), do: @png
  defp fixture(:jpeg), do: @jpeg
  defp fixture(:gif), do: @gif
  defp fixture(:webp), do: @webp
  defp fixture(:pdf), do: @pdf
  defp fixture(:script), do: @script
  defp fixture(:text), do: @script

  defp start_store do
    {:ok, pid} = Agent.start_link(fn -> %{objects: %{}, writes: []} end)
    %{pid: pid, transport: fn request -> handle(pid, request) end}
  end

  defp handle(pid, %{method: :put, key: key, body: body, headers: headers}) do
    content_type =
      Enum.find_value(headers, fn {name, value} -> if name == "content-type", do: value end)

    Agent.update(pid, fn state ->
      %{
        state
        | objects: Map.put(state.objects, key, %{body: body, content_type: content_type}),
          writes: state.writes ++ [key]
      }
    end)

    {:ok, %{status: 200, headers: %{}, body: ""}}
  end

  defp handle(pid, %{method: :get, key: key}) do
    case Agent.get(pid, & &1.objects[key]) do
      nil -> {:ok, %{status: 404, headers: %{}, body: ""}}
      %{body: body} -> {:ok, %{status: 200, headers: %{}, body: body}}
    end
  end

  defp fetch(store, key), do: Agent.get(store.pid, & &1.objects[key])
  defp writes(store), do: Agent.get(store.pid, & &1.writes)
end
