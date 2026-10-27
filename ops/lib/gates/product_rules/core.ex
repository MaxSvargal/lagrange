defmodule Ops.Gates.ProductRules.Core do
  @moduledoc "The core app's rules about its own source (`testing/FR-026`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules
  import Ops.Gates.SourceRules, only: [lib: 0]

  @candidates "apps/axonn/lib/axonn/design/reference/candidates.ex"
  @document "apps/axonn/lib/axonn/design/materializer/document.ex"
  @skill "apps/axonn/priv/design/frontend_design/SKILL.md"
  @environment "apps/axonn/lib/axonn/design/skills/_shared/environment.md"
  @paragraph_floor 40

  @impl true
  def rules do
    call_sites() ++ hosting() ++ documents()
  end

  defp call_sites do
    [
      only_in(
        "one_reference_search",
        lib(),
        code(re(~r/Discovery\.search\(/)),
        [@candidates],
        "searches for references outside #{@candidates} (`accounts/FR-030`)"
      ),
      requires(
        "one_reference_search",
        @candidates,
        code(re(~r/Discovery\.search\(/)),
        "no #{inspect(~r/Discovery\.search\(/)} found; the boundary's search is broken and passes over nothing"
      ),
      only_in(
        "refero_endpoint",
        "{apps,packages}/*/lib/**/*.{ex,exs}",
        text("api.refero.design"),
        ["apps/axonn/lib/axonn/design/refero/http.ex"],
        "names Refero's address; reach it through Axonn.Design.Refero.Research (`design/FR-056/S3`)",
        exact: true
      ),
      only_in(
        "unfence_callers",
        lib(),
        text("unfence("),
        [@document, "apps/axonn/lib/axonn/design/materializer/instrumentation.ex"],
        "calls `unfence/1`, which has one caller",
        exact: true
      ),
      forbids(
        "no_role_prompt_heredoc",
        "apps/axonn/lib/axonn/build/roles/*.ex",
        text(~s(prompt = """)),
        "builds a prompt from a heredoc; it belongs in the role's method.md (`agents/FR-290`)"
      )
    ]
  end

  defp hosting do
    sweep = "apps/axonn/lib/axonn/hosting/workers/idle_sandbox_sweep_worker.ex"

    [
      forbids(
        "mechanism_ref_opaque",
        "apps/axonn/lib/axonn/hosting/**/*.ex",
        &parses_mechanism_ref/1,
        "parses mechanism_ref; outside its mechanism it is stored, compared and handed back"
      ),
      requires(
        "mechanism_ref_opaque",
        "apps/axonn/lib/axonn/hosting/reconcile.ex",
        text(["MapSet.member?", " in "]),
        "reconciliation no longer compares mechanism refs"
      ),
      forbids(
        "one_stop_path",
        sweep,
        text([":mark_stopped", ":mark_stopping"]),
        "the sweep writes a sandbox state itself; Lifecycle.stop_sandbox/2 is the one stop path"
      ),
      requires(
        "one_stop_path",
        sweep,
        text("Lifecycle.stop_sandbox("),
        "the sweep calls Lifecycle.stop_sandbox/2 other than exactly once",
        1
      ),
      forbids(
        "stack_agnostic",
        lib(),
        code(re(~r/\b(mechanism|target_stack|stack)(:\s*|\s*(==|!=|in)\s*\[?\s*):[a-z]/)),
        "branches on a stack's name; read what the sandbox holds (`sandbox/FR-284`)"
      )
    ]
  end

  defp documents do
    [
      forbids(
        "one_document_boundary",
        lib() |> List.wrap() |> Enum.concat(["apps/*/assets/js/**/*.js"]),
        text("<[A-Za-z!"),
        "a second copy of the element-shaped-bytes rule; the boundary is Document.document_span/1"
      ),
      only_in(
        "one_document_boundary",
        lib(),
        text(["<!doctype\\s+html", "<\\/html\\s*>"]),
        [@document],
        "anchors on a document opener; only Axonn.Design.Materializer.Document does",
        exact: true
      ),
      forbids(
        "composed_method",
        "apps/axonn/lib/axonn/build/roles/*/method.md",
        text("frontend-design:excerpt"),
        "carries a pasted excerpt of the vendored skill (`design/021-FR-040/S3`)"
      ),
      rule("composed_method", fn root ->
        shared =
          for rel <- [@skill, @environment],
              path = Path.join(root, rel),
              File.regular?(path),
              paragraph <- paragraphs(File.read!(path)),
              do: paragraph

        for rel <- files(root, "apps/axonn/lib/axonn/design/skills/*/method.md"),
            own = File.read!(Path.join(root, rel)),
            copied = Enum.filter(shared, &String.contains?(own, &1)),
            copied != [],
            do: %{
              file: rel,
              line: nil,
              message:
                "repeats #{length(copied)} paragraph(s) of the shared method, first: #{String.slice(hd(copied), 0, 80)} (`design/021-FR-040/S3`)"
            }
      end)
    ]
  end

  @doc "The lines of `source` that parse a `mechanism_ref`."
  def parses_mechanism_ref(source) do
    patterns = [
      ~r/String\.(split|slice|at|starts_with\?|ends_with\?|contains\?)\s*\(\s*[^)]*mechanism_ref/,
      ~r/mechanism_ref\s*=~/,
      ~r/Regex\.\w+\([^)]*mechanism_ref/,
      ~r/:erlang\.list_to_pid|IEx\.Helpers\.pid|String\.to_charlist\s*\([^)]*mechanism_ref/,
      ~r/<<[^>]*>>\s*=\s*[^=]*mechanism_ref/
    ]

    for {line, n} <- Enum.with_index(String.split(source, "\n"), 1),
        String.contains?(line, "mechanism_ref"),
        not String.starts_with?(String.trim(line), "#"),
        Enum.any?(patterns, &(line =~ &1)),
        do: n
  end

  defp paragraphs(text) do
    text
    |> String.split(~r/\n\s*\n/)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(byte_size(&1) < @paragraph_floor))
    |> Enum.reject(&String.starts_with?(&1, "#"))
  end
end
