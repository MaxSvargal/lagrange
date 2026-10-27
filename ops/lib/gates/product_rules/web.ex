defmodule Ops.Gates.ProductRules.Web do
  @moduledoc "The web app's rules about its own source (`testing/FR-026`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @web "apps/axonn_web"
  @lib "apps/axonn_web/lib/axonn_web"
  @kit_lib "packages/lagrange_web_kit/lib/lagrange_web"
  @router "#{@lib}/router.ex"
  @endpoint "#{@lib}/endpoint.ex"
  @pane "#{@lib}/live/studio/element_pane.ex"
  @layout "#{@lib}/live/studio/layout.ex"
  @scope_hook "#{@kit_lib}/live/scope_hook.ex"
  @shell_hooks "#{@kit_lib}/shell/hooks.ex"
  @probe "#{@web}/dev/probes/interaction_probe_live.ex"
  @axonn_application "apps/axonn/lib/axonn/application.ex"

  @auth_declarations [
    "AshAuthentication.Phoenix.Router",
    "AshAuthentication.Plug.Helpers",
    "auth_routes",
    "sign_in_route",
    "sign_out_route",
    "reset_route",
    "confirm_route",
    "magic_sign_in_route",
    "ash_authentication_live_session",
    "load_from_session",
    "load_from_bearer"
  ]

  @platform_names [
    "Axonn.",
    "Ash.",
    "Repo",
    "Scope",
    "ScopeHook",
    "current_user",
    "current_scope",
    "tenant",
    "organization",
    "session[",
    "get_session"
  ]

  @routed_parents ~w(
    transcript_pane attachment_pane project_pane canvas_pane element_pane viewport_pane
    code_pane rail_pane gate_pane composer_pane queue_pane run_pane reading reading_offer
    view_pane
  )

  @guard "Application.compile_env(:axonn_web, :probe_routes)"

  @impl true
  def rules, do: auth() ++ surfaces() ++ studio() ++ routing()

  defp auth do
    [
      forbids(
        "one_auth_supervisor",
        "#{@lib}/application.ex",
        text("AshAuthentication.Supervisor"),
        "AxonnWeb.Application names AshAuthentication.Supervisor; the one supervisor is Axonn.Application's"
      ),
      requires(
        "one_auth_supervisor",
        @axonn_application,
        text("Lagrange.Platform.Application.children(Axonn.Repo"),
        "Axonn.Application no longer starts the platform list, which holds the one AshAuthentication.Supervisor"
      ),
      requires(
        "one_auth_supervisor",
        @axonn_application,
        text("otp_app: :axonn\n"),
        "Axonn.Application no longer passes otp_app: :axonn to the platform list's AshAuthentication.Supervisor"
      ),
      forbids(
        "one_auth_supervisor",
        @axonn_application,
        text("otp_app: :axonn_web"),
        "Axonn.Application names :axonn_web, an app it must never depend on"
      ),
      forbids(
        "internal_router_has_no_auth",
        "#{@lib}/internal_router.ex",
        code(text(@auth_declarations)),
        "the loopback-only internal router declares authentication; it belongs on AxonnWeb.Router"
      ),
      requires(
        "interaction_probe_reads_nothing",
        @probe,
        text("defmodule AxonnWeb.InteractionProbeLive"),
        "the interaction probe is not where the rule looks for it"
      ),
      forbids(
        "interaction_probe_reads_nothing",
        @probe,
        &probe_names/1,
        "the unauthenticated interaction probe names something that reads from the platform"
      ),
      forbids(
        "interaction_probe_reads_nothing",
        @probe,
        re(~r/^\s*on_mount\s/m),
        "the interaction probe declares a mount hook, which is how scope and session arrive"
      )
    ]
  end

  defp surfaces do
    [
      rule("preview_panel_reaches_its_states", fn root ->
        rel = "#{@lib}/components/studio/preview_panel.ex"

        for state <- ~w(refused stale unconfirmed),
            lines(root, rel, {"preview_panel", state}, text(":preview_poll, :#{state}")) == [],
            do: %{
              file: rel,
              line: nil,
              message:
                "declares :#{state} for :preview_poll and renders it nowhere (`studio/FR-004`)"
            }
      end),
      rule("lucide_glyphs", &unknown_glyphs/1),
      forbids(
        "kit_draws_no_svg",
        "#{@kit_lib}/shell/ui/*.ex",
        re(~r/<svg(?![\w-])/),
        "a kit module inlines an <svg>; draw the glyph with icon/1 (`studio/FR-264/S1`)",
        skip: ["#{@kit_lib}/shell/ui/progress_circle.ex"]
      ),
      forbids(
        "page_script_is_a_colocated_hook",
        ["#{@lib}/**/*.{ex,heex}", "#{@kit_lib}/**/*.{ex,heex}"],
        re(~r/^[ \t]*<script(?![^>]*(?:ColocatedHook|\bsrc=))[\s>]/m),
        "an inline <script>; write page JavaScript as `<script :type={Phoenix.LiveView.ColocatedHook}>`",
        skip: ["#{@kit_lib}/components/layouts/root.html.heex"]
      )
    ]
  end

  defp studio do
    [
      forbids(
        "reversal_is_the_inverse_edit",
        @pane,
        section(
          "defp reverse_application_property",
          "\n  defp reversal_params",
          text(~w(File.write File.cp push_event command Provision restart))
        ),
        "the reversal reaches a repaint or a second write path, or its section is gone"
      ),
      requires(
        "reversal_is_the_inverse_edit",
        @pane,
        section(
          "defp reverse_application_property",
          "\n  defp reversal_params",
          text("application_edit(")
        ),
        "the reversal no longer composes application_edit/3"
      ),
      requires(
        "reversal_is_the_inverse_edit",
        @pane,
        section("defp application_edit(", "\n  defp hand_to_agent", text("Studio.edit_element")),
        "the application edit no longer writes through Studio.edit_element/5"
      ),
      forbids(
        "application_write_restarts_nothing",
        @pane,
        section(
          "defp write_application_property",
          "\n  defp application_change",
          text(~w(Provision Sandbox restart Restart redeploy deploy_ boot))
        ),
        "the application write path restarts, redeploys or reprovisions, or its section is gone (`studio/FR-034`)"
      ),
      forbids(
        "frame_kinds_write_nothing",
        @pane,
        section(
          "--- `studio/FR-032`:",
          "\n  # `studio/FR-030`",
          text(~w(Workspace workspace_write File. System. Repository))
        ),
        "the application-frame handlers reach the workspace, or their section is gone (`studio/FR-032/S3`)"
      ),
      only_in(
        "one_canvas_writer",
        ["#{@lib}/live/studio*/**/*.ex", "#{@lib}/live/studio_live.ex"],
        re(~r/(assign|update)\([^)]*:(selected_canvas_item|user_edited)/),
        ["#{@lib}/live/studio/canvas/state.ex"],
        "writes the canvas selection or edit marks outside Canvas.State",
        exact: true
      ),
      requires(
        "one_inspection_panel",
        @layout,
        text("<Inspection.inspection_panel"),
        "the layout draws the inspection panel other than exactly once",
        1
      ),
      rule("one_inspection_panel", fn root ->
        subjects = length(lines(root, @layout, "inspected_subject", text("@inspected_subject")))

        guarded =
          length(lines(root, @layout, "inspected_subject_if", text(":if={@inspected_subject}")))

        if subjects == guarded + 1,
          do: [],
          else: [
            %{
              file: @layout,
              line: nil,
              message:
                "@inspected_subject is read #{subjects} times with #{guarded} :if guards; expected one read beyond them"
            }
          ]
      end),
      rule("studio_presses_answered", &unanswered_presses/1)
    ]
  end

  defp routing do
    [
      requires(
        "tenant_scope_wired",
        @router,
        text("live_session :tenant_scoped"),
        "the tenant-scoped routes are no longer in a live_session"
      ),
      requires(
        "tenant_scope_wired",
        @router,
        section(
          "live_session :tenant_scoped",
          "\n  end\n",
          code(text("{LagrangeWeb.Shell.Hooks, :tenant}"))
        ),
        "live_session :tenant_scoped does not run LagrangeWeb.Shell.Hooks' :tenant stage"
      ),
      requires(
        "tenant_scope_wired",
        @shell_hooks,
        section(
          "    tenant: [",
          "\n    ],",
          code(text("{LagrangeWeb.Live.ScopeHook, :default}"))
        ),
        "LagrangeWeb.Shell.Hooks' :tenant stage does not run LagrangeWeb.Live.ScopeHook"
      ),
      requires(
        "tenant_scope_wired",
        @scope_hook,
        re(~r/Binding\.from_session\(session[,)]/),
        "ScopeHook no longer derives scope from the session"
      ),
      requires(
        "tenant_scope_wired",
        @scope_hook,
        text("socket.assigns[:current_user]"),
        "ScopeHook no longer takes its actor from socket.assigns[:current_user]"
      ),
      forbids(
        "tenant_scope_wired",
        @scope_hook,
        re(~r/\bScope\.from_session\(|Ash\.get\(\s*Lagrange\.Accounts\.User|subject_to_user/),
        "ScopeHook builds scope or its actor without the membership check; use Lagrange.Accounts.Binding.from_session/2"
      ),
      requires(
        "cold_start_before_body",
        @endpoint,
        &cold_start_first/1,
        "the cold-start plug is mounted after the body parser"
      ),
      requires(
        "host_only_session_cookie",
        @endpoint,
        &session_options(&1, ["store: :cookie", ~s(key: "_axonn_web_key"), "same_site:"]),
        "@session_options is not found, or lacks store: :cookie, its key or same_site"
      ),
      forbids(
        "host_only_session_cookie",
        @endpoint,
        &session_domain/1,
        "@session_options declares a :domain, which sends the session cookie to every subdomain"
      ),
      rule("probe_routes_compiled_out", &unguarded_probes/1)
    ]
  end

  defp probe_names(source) do
    source
    |> code_of()
    |> String.split("\n")
    |> Enum.map(&if(String.starts_with?(String.trim_leading(&1), "<%!--"), do: "", else: &1))
    |> Enum.join("\n")
    |> text(@platform_names).()
  end

  defp cold_start_first(source) do
    case String.split(source, "plug AxonnWeb.Api.BodyParser", parts: 2) do
      [before, _] -> if before =~ "plug AxonnWeb.Plugs.ColdStart", do: [1], else: []
      _ -> []
    end
  end

  defp session_options(source, wanted) do
    case Regex.run(~r/@session_options \[(.*?)\n  \]/s, source) do
      [_, options] -> if Enum.all?(wanted, &String.contains?(options, &1)), do: [1], else: []
      _ -> []
    end
  end

  defp session_domain(source) do
    case Regex.run(~r/@session_options \[(.*?)\n  \]/s, source) do
      [_, options] -> if options =~ ~r/(^|[\s,\[])domain:/, do: [1], else: []
      _ -> []
    end
  end

  defp unknown_glyphs(root) do
    icons = Path.join(root, "deps/lucide/icons")
    plugin = Path.join(root, "#{@web}/assets/vendor/lucide.js")

    filled =
      with {:ok, js} <- File.read(plugin),
           [list] <- Regex.run(~r/const FILLED = \[([^\]]*)\]/, js, capture: :all_but_first) do
        ~r/"([a-z0-9-]+)"/ |> Regex.scan(list, capture: :all_but_first) |> List.flatten()
      else
        _ -> []
      end

    case File.ls(icons) do
      {:ok, files} ->
        glyphs =
          for(file <- files, Path.extname(file) == ".svg", do: Path.basename(file, ".svg"))
          |> Enum.concat(Enum.map(filled, &(&1 <> "-filled")))
          |> MapSet.new()

        for rel <-
              files(root, [
                "#{@web}/lib/**/*.{ex,exs,heex}",
                "#{@web}/assets/js/**/*.js",
                "#{@kit_lib}/**/*.{ex,exs,heex}"
              ]),
            [name] <- Regex.scan(~r/lucide-[a-z0-9-]+/, File.read!(Path.join(root, rel))),
            not MapSet.member?(glyphs, String.replace_prefix(name, "lucide-", "")),
            uniq: true,
            do: %{file: rel, line: nil, message: "#{name} is not a glyph in deps/lucide/icons"}

      {:error, _} ->
        [
          %{
            file: "deps/lucide/icons",
            line: nil,
            message: "the pinned Lucide set is not installed"
          }
        ]
    end
  end

  defp unanswered_presses(root) do
    routes = File.read!(Path.join(root, "#{@lib}/live/studio/routes.ex"))
    events = route_keys(routes, :events)
    component_presses = route_keys(routes, :component_presses)

    templates =
      files(root, [
        "#{@lib}/components/studio/**/*.ex",
        "#{@kit_lib}/shell/transcript*.ex",
        "#{@lib}/live/studio/**/*.ex",
        "#{@lib}/live/studio_live.ex",
        "#{@lib}/live/home_live.ex"
      ])

    pressed =
      templates
      |> Enum.flat_map(
        &Regex.scan(~r/phx-(?:click|submit|change)="([^"]+)"/, File.read!(Path.join(root, &1)))
      )
      |> Enum.map(&List.last/1)
      |> Enum.uniq()

    routed = Enum.map(@routed_parents, &"#{@lib}/live/studio/#{&1}.ex")

    handled_by_clause =
      files(root, ["#{@web}/lib/**/*.ex", "#{@kit_lib}/**/*.ex"])
      |> Enum.reject(&(&1 in routed))
      |> Enum.flat_map(
        &Regex.scan(~r/(?:handle_event|own_event)\(\s*"([^"]+)"/, File.read!(Path.join(root, &1)))
      )
      |> MapSet.new(&List.last/1)

    vacuous =
      if "select_view" in pressed and "answer_briefing" in pressed,
        do: [],
        else: [
          %{file: @lib, line: nil, message: "the press scan found none of the presses it knows"}
        ]

    vacuous ++
      for event <- pressed,
          owners = Enum.count([event in events, event in component_presses], & &1),
          not (owners == 1 or (owners == 0 and event in handled_by_clause)),
          do: %{
            file: "#{@lib}/live/studio/routes.ex",
            line: nil,
            message: "#{event} is answered #{owners} times by the routes, and by no clause"
          }
  end

  defp route_keys(source, name) do
    {_, keys} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {:@, _, [{^name, _, [{:%{}, _, pairs}]}]} = node, acc ->
          {node, acc ++ for({key, _} <- pairs, is_binary(key), do: key)}

        node, acc ->
          {node, acc}
      end)

    keys
  end

  defp unguarded_probes(root) do
    source = File.read!(Path.join(root, @router))
    occurrences = length(String.split(source, @guard)) - 1

    blocks =
      ~r/^( *)if Application\.compile_env\(:axonn_web, :probe_routes\) do\n(.*?)^\1end$/ms
      |> Regex.scan(source)
      |> Enum.map(fn [_, _indent, block] -> block end)

    guarded = Enum.join(blocks, "\n")
    paths = &(Regex.scan(~r|live "(/probe/[^"]+)"|, &1) |> Enum.map(fn [_, path] -> path end))
    declared = paths.(source)

    [
      {occurrences == 2, "expected exactly two :probe_routes guards, found #{occurrences}"},
      {length(blocks) == occurrences,
       "a :probe_routes guard is not an `if ... do` block closed at its own indentation"},
      {guarded =~ ~s|live "/probe", TenantProbeLive|, "/workspace/probe is outside every guard"},
      {declared != [], "no /probe/* routes found in the router at all"},
      {Enum.sort(declared) == Enum.sort(paths.(guarded)),
       "probe routes declared outside the guard: #{inspect(declared -- paths.(guarded))}"},
      {guarded =~ ~s|live "/probe/interaction"|, "the interaction probe is outside every guard"},
      {guarded =~ ~s|live "/dev/surfaces", SurfacesProbeLive|,
       "/dev/surfaces is outside every guard"}
    ]
    |> Enum.reject(&elem(&1, 0))
    |> Enum.map(
      &%{file: @router, line: nil, message: elem(&1, 1) <> "; it would ship to production"}
    )
  end
end
