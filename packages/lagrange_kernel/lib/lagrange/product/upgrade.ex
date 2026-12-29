if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade do
    @moduledoc """
    What a package's `<package>.upgrade <from> <to>` task applies to a product
    (`platform/FR-075`): each step keyed to the framework commit that made its
    change, run when the commit lies between the two refs. A ref git cannot
    place counts as between, since every step changes nothing on a product it
    already holds.
    """
    @moduledoc tier: :extension

    use Gettext, backend: Lagrange.Accounts.Gettext

    alias Sourceror.Zipper

    @doc """
    Applies each `{commit, step}` whose commit `to` holds and `from` does not,
    as the framework `checkout` (default `deps/lagrange`) places them. A step
    written `{commit, step, covers: rows}` names the `api.snapshot` rows it
    rewrites in a product (`platform/FR-100`, `platform/FR-101`).
    """
    @spec run(
            Igniter.t(),
            String.t(),
            String.t(),
            [
              {String.t(), (Igniter.t() -> Igniter.t())}
              | {String.t(), (Igniter.t() -> Igniter.t()), [covers: [String.t()]]}
            ],
            Path.t() | nil
          ) ::
            Igniter.t()
    def run(igniter, from, to, steps, checkout \\ nil) do
      checkout = checkout || "deps/lagrange"

      applied =
        for entry <- steps,
            ancestor?(checkout, elem(entry, 0), from) != true,
            ancestor?(checkout, elem(entry, 0), to) != false,
            do: elem(entry, 1)

      if applied == [],
        do: igniter,
        else: Enum.reduce(applied, include_sources(igniter), & &1.(&2))
    end

    @doc false
    @spec rename(Igniter.t(), [{module(), module()}]) :: Igniter.t()
    def rename(igniter, pairs),
      do:
        Enum.reduce(pairs, igniter, fn {old, new}, acc ->
          Igniter.Refactors.Rename.rename_module(acc, old, new)
        end)

    # Rewrites every call of `module.function/arity` into `new_module.new_function`,
    # appending `extra`, quoted arguments, when the target is written
    # `{new_module, new_function, extra}`. It adds one notice per rewritten call
    # naming its file and line, and `answers`: what the new function answers that
    # the old one did not, as the step states it (`platform/FR-141`). No call, no
    # rewrite and no notice.
    @doc false
    @spec rename_call(
            Igniter.t(),
            {module(), atom(), arity()},
            {module(), atom()} | {module(), atom(), [Macro.t()]},
            String.t() | nil
          ) :: Igniter.t()
    def rename_call(igniter, {module, function, arity} = call, target, answers \\ nil) do
      {new_module, new_function, extra} =
        case target do
          {new_module, new_function} -> {new_module, new_function, []}
          {_new_module, _new_function, _extra} -> target
        end

      extra = Enum.map(extra, &(&1 |> Sourceror.to_string() |> Sourceror.parse_string!()))

      call? = &Igniter.Code.Function.function_call?(&1, {module, function}, arity)

      retarget = fn zipper ->
        case {call?.(zipper), zipper.node} do
          {true, {{:., dot, [_module, ^function]}, meta, args}} ->
            Zipper.replace(zipper, {{:., dot, [new_module, new_function]}, meta, args ++ extra})

          {true, {:|>, pipe, [left, {{:., dot, [_module, ^function]}, meta, args}]}} ->
            Zipper.replace(
              zipper,
              {:|>, pipe, [left, {{:., dot, [new_module, new_function]}, meta, args ++ extra}]}
            )

          _other ->
            zipper
        end
      end

      igniter = include_sources(igniter)
      sites = call_sites(igniter, call)

      igniter =
        for path <- sites |> Enum.map(&elem(&1, 0)) |> Enum.uniq(), reduce: igniter do
          igniter ->
            Igniter.update_elixir_file(igniter, path, &{:ok, Zipper.traverse(&1, retarget)})
        end

      retargeted =
        "now calls #{inspect(new_module)}.#{new_function}/#{arity + length(extra)} in place of " <>
          "#{inspect(module)}.#{function}/#{arity}"

      for {path, line, count} <- sites, reduce: igniter do
        igniter ->
          Igniter.add_notice(
            igniter,
            Enum.join(["#{path}:#{line} #{retargeted}#{calls(count)}" | List.wrap(answers)], ": ")
          )
      end
    end

    # Rewrites every other reference to `module`, aliased or written in full, into
    # `replacement`, the expression naming its public home, and adds one notice
    # per reference naming its file and line (`engine/FR-574`). With no
    # replacement it only adds the notices. A product's `alias module` line goes
    # once nothing in its file names the module. Run it after the module's
    # `rename_call/4`s.
    @doc false
    @spec retarget_module(Igniter.t(), module(), Macro.t() | nil) :: Igniter.t()
    def retarget_module(igniter, module, replacement \\ nil) do
      igniter = include_sources(igniter)
      short = module |> Module.split() |> List.last()
      reference? = &module_reference?(&1, module)
      directive? = &alias_directive?(&1.node, module)

      files =
        for source <- Rewrite.sources(igniter.rewrite),
            path = Rewrite.Source.get(source, :path),
            String.ends_with?(path, [".ex", ".exs"]),
            String.contains?(Rewrite.Source.get(source, :content), short),
            do: {path, source |> call_lines(reference?) |> Enum.uniq() |> Enum.sort()}

      for {path, _lines} <- files, reduce: igniter do
        igniter ->
          Igniter.update_elixir_file(igniter, path, fn zipper ->
            zipper =
              zipper
              |> Zipper.traverse(
                &if(replacement && reference?.(&1), do: Zipper.replace(&1, replacement), else: &1)
              )
              |> Zipper.top()

            if Zipper.find(zipper, &named_by_alias?(&1, short)),
              do: {:ok, zipper},
              else:
                {:ok,
                 zipper |> Igniter.Code.Common.remove_all_matches(directive?) |> Zipper.top()}
          end)
      end
      |> notice_references(files, module, replacement)
    end

    defp notice_references(igniter, files, module, replacement) do
      named =
        if replacement,
          do: "names #{inspect(module)}; now #{Macro.to_string(replacement)}",
          else: "names #{inspect(module)}, which a product may not name: call its public home"

      for {path, lines} <- files, line <- lines, reduce: igniter do
        igniter -> Igniter.add_notice(igniter, "#{path}:#{line} #{named}")
      end
    end

    # Renames `field` to `new_field` in each `%module{}` pattern, aliased or
    # written in full, and in the map patterns of the function heads of a
    # `defimpl` for `module`, with one notice per site naming its file and line
    # (`engine/FR-574`). Run it before `retarget_module/3` moves `module`.
    @doc false
    @spec rename_struct_field(Igniter.t(), module(), atom(), atom()) :: Igniter.t()
    def rename_struct_field(igniter, module, field, new_field) do
      igniter = include_sources(igniter)
      short = module |> Module.split() |> List.last()
      rename = &rename_field(&1, module, field, new_field)

      files =
        for source <- Rewrite.sources(igniter.rewrite),
            path = Rewrite.Source.get(source, :path),
            String.ends_with?(path, [".ex", ".exs"]),
            String.contains?(Rewrite.Source.get(source, :content), short),
            lines = field_lines(source, rename),
            lines != [],
            do: {path, lines}

      for {path, lines} <- files, reduce: igniter do
        igniter ->
          igniter
          |> Igniter.update_elixir_file(path, fn zipper ->
            {:ok, Zipper.traverse(zipper, &(rename.(&1) || &1))}
          end)
          |> then(fn igniter ->
            for line <- lines, reduce: igniter do
              igniter ->
                Igniter.add_notice(
                  igniter,
                  "#{path}:#{line} reads `#{new_field}` of the struct in place of " <>
                    "#{inspect(module)}'s `#{field}`"
                )
            end
          end)
      end
    end

    defp field_lines(source, rename) do
      {_zipper, lines} =
        source
        |> Rewrite.Source.get(:quoted)
        |> Zipper.zip()
        |> Zipper.traverse([], fn zipper, lines ->
          if rename.(zipper), do: {zipper, [line(zipper.node) | lines]}, else: {zipper, lines}
        end)

      lines |> Enum.uniq() |> Enum.sort()
    end

    defp rename_field(%Zipper{node: {:%, meta, [_name, map]}} = zipper, module, field, new_field) do
      renamed = rename_key(map, field, new_field)

      if renamed != map and names?(Zipper.down(zipper), module),
        do:
          Zipper.replace(zipper, {:%, meta, [zipper |> Zipper.down() |> Zipper.node(), renamed]})
    end

    defp rename_field(
           %Zipper{node: {:defimpl, meta, [protocol, opts | body]}} = zipper,
           module,
           field,
           new_field
         ) do
      renamed =
        Macro.prewalk(body, fn
          {:def, def_meta, [head | rest]} ->
            {:def, def_meta, [Macro.prewalk(head, &rename_key(&1, field, new_field)) | rest]}

          node ->
            node
        end)

      if renamed != body and implements_for?(zipper, module),
        do: Zipper.replace(zipper, {:defimpl, meta, [protocol, opts | renamed]})
    end

    defp rename_field(_zipper, _module, _field, _new_field), do: nil

    defp implements_for?(zipper, module) do
      case Zipper.find(zipper, &match?({{:__block__, _, [:for]}, _}, &1)) do
        nil -> false
        option -> option |> Zipper.down() |> Zipper.right() |> names?(module)
      end
    end

    defp rename_key({:%{}, meta, pairs}, field, new_field) do
      {:%{}, meta,
       Enum.map(pairs, fn
         {{:__block__, key_meta, [^field]}, value} -> {{:__block__, key_meta, [new_field]}, value}
         pair -> pair
       end)}
    end

    defp rename_key(node, _field, _new_field), do: node

    defp module_reference?(%Zipper{node: {:__aliases__, _, parts}} = zipper, module) do
      parent = Zipper.up(zipper)

      Enum.all?(parts, &is_atom/1) and not match?(%Zipper{node: {:alias, _, _}}, parent) and
        names?(zipper, module)
    end

    defp module_reference?(_zipper, _module), do: false

    # Igniter reads no alias inside a function head, so a reference there is
    # expanded in the env of the definition around it.
    defp names?(%Zipper{node: {:__aliases__, _, parts}} = zipper, module) do
      Igniter.Code.Common.nodes_equal?(zipper, module) or
        with %Zipper{} = definition <- definition(zipper),
             {:ok, env} <- Igniter.Code.Common.current_env(definition),
             {:alias, ^module} <- Macro.Env.expand_alias(env, [], parts) do
          true
        else
          _ -> false
        end
    end

    defp names?(zipper, module), do: Igniter.Code.Common.nodes_equal?(zipper, module)

    defp definition(nil), do: nil

    defp definition(%Zipper{node: {kind, _, _}} = zipper)
         when kind in [:def, :defp, :defmacro, :defmacrop],
         do: zipper

    defp definition(zipper), do: zipper |> Zipper.up() |> definition()

    defp named_by_alias?({:alias, _, _}, _short), do: false

    defp named_by_alias?({:__aliases__, _, [head | _]}, short) when is_atom(head),
      do: Atom.to_string(head) == short

    defp named_by_alias?(_node, _short), do: false

    defp alias_directive?({:alias, _, [{:__aliases__, _, parts}]}, module),
      do:
        Enum.all?(parts, &is_atom/1) and
          Enum.map(parts, &Atom.to_string/1) == Module.split(module)

    defp alias_directive?(_node, _module), do: false

    # Adds one notice per call of `module.function/arity` in the product's Elixir
    # sources, naming its file and line, the call, and `answer`: what the caller
    # changes by hand. `keep?` takes the call's arguments, a piped value first,
    # and answers whether the call is named. Rewrites nothing, and a product
    # without such a call gets no notice.
    @doc false
    @spec notice_calls(
            Igniter.t(),
            {module(), atom(), arity()},
            String.t(),
            ([Macro.t()] -> boolean())
          ) :: Igniter.t()
    def notice_calls(igniter, {module, function, arity}, answer, keep? \\ fn _ -> true end) do
      igniter = include_sources(igniter)
      call? = &Igniter.Code.Function.function_call?(&1, {module, function}, arity)

      kept? = fn zipper ->
        case arguments(zipper) do
          {:ok, args} -> call?.(zipper) and keep?.(args)
          :piped -> false
        end
      end

      for {path, line, count} <- sites(igniter, kept?), reduce: igniter do
        igniter ->
          Igniter.add_notice(
            igniter,
            "#{path}:#{line} calls #{inspect(module)}.#{function}/#{arity}#{calls(count)}: #{answer}"
          )
      end
    end

    # Adds one notice per reference to any of `modules` in the product's Elixir
    # sources, naming its file and line, the module, and `answer`. Rewrites nothing.
    @doc false
    @spec notice_modules(Igniter.t(), [module()], String.t()) :: Igniter.t()
    def notice_modules(igniter, modules, answer) do
      igniter = include_sources(igniter)

      for source <- Rewrite.sources(igniter.rewrite),
          path = Rewrite.Source.get(source, :path),
          String.ends_with?(path, [".ex", ".exs"]),
          content = Rewrite.Source.get(source, :content),
          module <- modules,
          String.contains?(content, module |> Module.split() |> List.last()),
          line <- source |> call_lines(&module_reference?(&1, module)) |> Enum.uniq(),
          reduce: igniter do
        igniter ->
          Igniter.add_notice(igniter, "#{path}:#{line} names #{inspect(module)}: #{answer}")
      end
    end

    # Adds one notice per product module that declares `@behaviour behaviour`
    # and defines `function/arity`, naming its file and the definition's line,
    # and `answer`: what the implementation changes by hand. Rewrites nothing.
    @doc false
    @spec notice_callbacks(Igniter.t(), {module(), atom(), arity()}, String.t()) :: Igniter.t()
    def notice_callbacks(igniter, {behaviour, function, arity}, answer) do
      igniter = include_sources(igniter)

      for source <- Rewrite.sources(igniter.rewrite),
          path = Rewrite.Source.get(source, :path),
          String.ends_with?(path, [".ex", ".exs"]),
          quoted = Rewrite.Source.get(source, :quoted),
          implements?(quoted, behaviour),
          line <- definition_lines(quoted, function, arity),
          reduce: igniter do
        igniter ->
          Igniter.add_notice(
            igniter,
            "#{path}:#{line} implements #{inspect(behaviour)}.#{function}/#{arity}: #{answer}"
          )
      end
    end

    defp implements?(quoted, behaviour) do
      quoted
      |> Zipper.zip()
      |> Zipper.find(fn
        {:@, _, [{:behaviour, _, [name]}]} -> alias_parts(name) == Module.split(behaviour)
        _ -> false
      end)
      |> Kernel.!=(nil)
    end

    defp alias_parts({:__aliases__, _, parts}) when is_list(parts),
      do: Enum.map(parts, &to_string/1)

    defp alias_parts(_), do: nil

    defp definition_lines(quoted, function, arity) do
      {_zipper, lines} =
        quoted
        |> Zipper.zip()
        |> Zipper.traverse([], fn zipper, lines ->
          case zipper.node do
            {:def, meta, [head | _]} ->
              if defines?(head, function, arity),
                do: {zipper, [Keyword.get(meta, :line) | lines]},
                else: {zipper, lines}

            _ ->
              {zipper, lines}
          end
        end)

      lines |> Enum.uniq() |> Enum.sort()
    end

    defp defines?({:when, _, [head | _]}, function, arity), do: defines?(head, function, arity)

    defp defines?({function, _, args}, function, arity) when is_list(args),
      do: length(args) == arity

    defp defines?(_head, _function, _arity), do: false

    defp arguments(%Zipper{node: {:|>, _, [left, {_call, _, args}]}}), do: {:ok, [left | args]}

    defp arguments(%Zipper{node: {_call, _, args} = node} = zipper) when is_list(args) do
      case Zipper.up(zipper) do
        %Zipper{node: {:|>, _, [_left, ^node]}} -> :piped
        _parent -> {:ok, args}
      end
    end

    defp arguments(_zipper), do: {:ok, []}

    defp call_sites(igniter, {module, function, arity}),
      do: sites(igniter, &Igniter.Code.Function.function_call?(&1, {module, function}, arity))

    defp sites(igniter, call?) do
      for source <- Rewrite.sources(igniter.rewrite),
          path = Rewrite.Source.get(source, :path),
          String.ends_with?(path, [".ex", ".exs"]),
          {line, count} <- source |> call_lines(call?) |> Enum.frequencies() do
        {path, line, count}
      end
      |> Enum.sort()
    end

    defp calls(1), do: ""
    defp calls(count), do: " (#{count} calls on this line)"

    defp call_lines(source, call?) do
      {_zipper, lines} =
        source
        |> Rewrite.Source.get(:quoted)
        |> Zipper.zip()
        |> Zipper.traverse([], fn zipper, lines ->
          if call?.(zipper), do: {zipper, [line(zipper.node) | lines]}, else: {zipper, lines}
        end)

      lines
    end

    defp line({_form, meta, _args}), do: Keyword.get(meta, :line)

    @host_variables ~w(ROOT RELEASE PRODUCT_ENV ASSET_APPS DEPLOY_MARKER KEEP_RELEASES KEEP_STAGED
                       SLOT_ENV HEALTH_WINDOW EDGE_SETTLE EDGE_ASK SYSTEMCTL JOURNALCTL SLOT_HEALTH
                       CGROUP_ROOT SELF_CGROUP DEPLOY_LOCK DEPLOY_LOG DEPLOY_OUTCOME ACCOUNTS_ENV
                       BUILD_DIR GATEWAY_ROOT PLAYBOOK PIN_FILE REPO_ROOT HOST_ANSIBLE ADMIN_USER
                       READY_PORTS READY_TRIES)
    @accounts for role <- ~w(SERVE BUILD CUTOVER), part <- ~w(USER HOME), do: "#{role}_#{part}"
    @caddy ~w(ASK_\\w+ \\w+_UPSTREAM TLS_ISSUER BASE_DOMAIN)
    @frozen "(?!DB_|AI_|SECRET_KEY_BASE|PREVIEW_FRAME_ANCESTORS)"
    @pin_line ~r/^(?:AXONN|LAGRANGE)_#{@frozen}(\w+)=/m
    @jinja ~r/\{\{(?:[^{}'"]|'[^']*'|"[^"]*"|(\{(?:[^{}'"]|'[^']*'|"[^"]*"|(?1))*\}))*\}\}|\{%.*?%\}/s
    @generated "# Generated by `mix lagrange.host.playbook`"
    @services_names {~r{^services\.env$}, [{~r/^AXONN_#{@frozen}/m, "LAGRANGE_"}]}
    @bare_jinja ~r/^(\s*(?:-\s+)?)((?:when|that|failed_when|changed_when|until):)(?=\s|$)(.*)$/
    @shadows ~r/^\s*((?:lagrange|axonn)_(?:pin|services_file))\s*:/m

    @doc """
    Renames the product's copy of the framework's `axonn` names (`platform/FR-080`),
    reading the framework's pin names from `services.env` at `ref` in `checkout`. A name
    the product's `runtime.exs` reads keeps its `AXONN_` name in the host env files and
    the Ansible sources, which feed that runtime.
    """
    @spec rename_old_names(Igniter.t(), Path.t() | nil, String.t()) :: Igniter.t()
    def rename_old_names(igniter, checkout \\ nil, ref \\ "HEAD") do
      {igniter, product_pins} = read(igniter, "services.env")
      {igniter, runtime} = runtime_names(igniter)
      names = framework_names([product_pins, show(checkout, ref, "services.env")]) -- runtime
      host = @host_variables -- runtime

      rules = [
        @services_names,
        {~r{^ops/host/[^/]+\.env$},
         [{~r/^((?:export\s+)?)AXONN_(#{Enum.join(host, "|")})=/m, "\\1LAGRANGE_\\2="}]},
        {~r{^mix\.exs$}, [{~r/\bAXONN_RELEASE_COMMIT\b/, "LAGRANGE_RELEASE_COMMIT"}]},
        {~r{^ops/caddy/Caddyfile$},
         [{~r/\bAXONN_(#{Enum.join(@caddy, "|")})\b/, "LAGRANGE_\\1"}]},
        {~r{^ops/ansible/.+\.(?:ya?ml|j2|ini)$}, ansible(names, runtime)},
        {~r{^ops/ansible/.+\.ya?ml$},
         [
           {~r/^(\s*(?:-\s+)?(?:register|loop_var):\s*["']?)axonn_(\w+)/m, "\\1lagrange_\\2"},
           &bare_jinja/1
         ]},
        {~r{^ops/ansible/.+\.ini$}, [{~r/(^|[ \t])axonn_(\w+)([ \t]*=)/m, "\\1lagrange_\\2\\3"}]}
      ]

      for path <- candidates(igniter),
          {pattern, rewrites} <- rules,
          Regex.match?(pattern, path),
          reduce: igniter do
        igniter ->
          Igniter.update_file(igniter, path, fn source ->
            Rewrite.Source.update(source, :content, &rewrite(&1, rewrites))
          end)
      end
    end

    defp ansible(names, runtime) do
      [
        {~r/\baxonn_slot_table\b/, "lagrange_default_slot_table"},
        {~r/^(\s*(?:-\s+)?)axonn_(\w+):/m, "\\1lagrange_\\2:"},
        {@jinja, &__MODULE__.lagrange_variables/1},
        {~r/\bAXONN_(?=\[)/, "LAGRANGE_"},
        {~r/\bAXONN_#{keep(runtime)}(#{Enum.join(names, "|")})\b/, "LAGRANGE_\\1"},
        {~r/\baxonn-(lima|molecule-host)\b/, "lagrange-\\1"}
      ]
    end

    defp keep([]), do: ""
    defp keep(runtime), do: "(?!(?:#{Enum.join(runtime, "|")})\\b)"

    defp bare_jinja(content),
      do: content |> String.split("\n") |> bare_jinja(nil, []) |> Enum.join("\n")

    defp bare_jinja([], _value, acc), do: Enum.reverse(acc)

    defp bare_jinja([line | rest], value, acc) do
      case Regex.run(@bare_jinja, line) do
        [_line, prefix, key, expression] ->
          column = String.length(prefix)
          value = {column, String.trim(expression) == ""}
          bare_jinja(rest, value, [prefix <> key <> lagrange_variables(expression) | acc])

        nil ->
          if within?(line, value),
            do: bare_jinja(rest, value, [lagrange_variables(line) | acc]),
            else: bare_jinja(rest, nil, [line | acc])
      end
    end

    defp within?(_line, nil), do: false

    defp within?(line, {column, list?}) do
      indent = String.length(line) - String.length(String.trim_leading(line, " "))

      String.trim(line) == "" or indent > column or
        (list? and indent == column and String.starts_with?(String.trim_leading(line), "- "))
    end

    defp runtime_names(igniter) do
      paths =
        if igniter.assigns[:test_mode?],
          do: igniter.assigns[:test_files] |> Map.keys(),
          else:
            Path.wildcard("config/runtime.exs") ++
              Path.wildcard(Path.join(["apps", "*", "config/runtime.exs"]))

      for path <- paths, path =~ ~r{(^|/)config/runtime\.exs$}, reduce: {igniter, []} do
        {igniter, names} ->
          {igniter, text} = read(igniter, path)
          found = for [_name, name] <- Regex.scan(~r/\bAXONN_([A-Z0-9_]+)\b/, text), do: name
          {igniter, Enum.uniq(names ++ found)}
      end
    end

    defp show(checkout, ref, path) do
      case System.cmd("git", ["-C", checkout || "deps/lagrange", "show", "#{ref}:#{path}"],
             stderr_to_stdout: true
           ) do
        {text, 0} -> text
        _unreadable -> ""
      end
    end

    defp framework_names(pin_texts) do
      pins = for text <- pin_texts, [_line, name] <- Regex.scan(@pin_line, text), do: name
      Enum.uniq(@host_variables ++ @accounts ++ @caddy ++ ["RELEASE_COMMIT" | pins])
    end

    @doc false
    def lagrange_variables(expression),
      do: Regex.replace(~r/\baxonn_(\w+)/, expression, "lagrange_\\1")

    @doc """
    Drops each line of the product's `services.env` that the framework's
    `services.env` at `from` in `checkout` holds unchanged, a stale copy of the old
    default (`deployment/FR-053`). A line that equals only the framework's pin at `to`
    stays, as a hold, and a line that differs is an override; a notice names both.
    A file left with no pin goes.
    """
    @spec drop_framework_pins(Igniter.t(), Path.t() | nil, String.t(), String.t()) ::
            Igniter.t()
    def drop_framework_pins(igniter, checkout \\ nil, from \\ "HEAD", to \\ "HEAD") do
      {_path, [{pattern, replacement}]} = @services_names

      stale =
        checkout |> show(from, "services.env") |> String.replace(pattern, replacement) |> pins()

      current = pins(show(checkout, to, "services.env"))

      case read(igniter, "services.env") do
        {igniter, ""} -> igniter
        {igniter, product} -> drop_pins(igniter, String.split(product, "\n"), stale, current)
      end
    end

    defp drop_pins(igniter, lines, stale, current) do
      kept = Enum.reject(lines, &(pin(&1) != nil and pin(&1) in stale))
      held = for line <- kept, pin(line) in current, do: line

      overrides =
        for line <- kept,
            {key, _value} = pin <- [pin(line)],
            pin not in current,
            Enum.any?(current, &(elem(&1, 0) == key)),
            do: line

      igniter =
        cond do
          not Enum.any?(kept, &pin/1) ->
            Igniter.rm(igniter, "services.env")

          kept == lines ->
            igniter

          true ->
            Igniter.update_file(igniter, "services.env", fn source ->
              Rewrite.Source.update(source, :content, Enum.join(kept, "\n"))
            end)
        end

      igniter
      |> notice(overrides, "services.env overrides the framework's pins with:\n")
      |> notice(
        held,
        "services.env holds these at the framework's new default, so they stay when the " <>
          "framework moves on; delete any you do not mean to hold:\n"
      )
    end

    defp notice(igniter, [], _intro), do: igniter

    defp notice(igniter, lines, intro),
      do: Igniter.add_notice(igniter, intro <> Enum.join(lines, "\n"))

    @doc """
    Names each product Ansible file that sets `lagrange_pin` or `lagrange_services_file`,
    which shadows the pins `mix lagrange.host.playbook` writes into the generated
    `group_vars/all/extensions.yml` (`deployment/FR-053`). The files stay as they are.
    """
    @spec notice_pin_shadows(Igniter.t()) :: Igniter.t()
    def notice_pin_shadows(igniter) do
      Enum.reduce(candidates(igniter), igniter, fn path, igniter ->
        with true <- path =~ ~r{^ops/ansible/.+\.ya?ml$},
             {igniter, text} <- read(igniter, path),
             false <- String.starts_with?(text, @generated),
             [_ | _] = found <- Regex.scan(@shadows, text, capture: :all_but_first) do
          Igniter.add_notice(
            igniter,
            "#{path} sets #{found |> List.flatten() |> Enum.uniq() |> Enum.join(", ")}, which " <>
              "shadows the pins `mix lagrange.host.playbook` writes from services.env into " <>
              "group_vars/all/extensions.yml next to site.yml; delete it there so the generated pins apply."
          )
        else
          _no_shadow -> igniter
        end
      end)
    end

    @doc """
    Adds the host playbook check to the product's `mix precommit` gate when
    its `site.yml` is the one `mix lagrange.host.playbook` derives
    (`deployment/FR-095`).
    """
    @spec gate_host_playbook(Igniter.t()) :: Igniter.t()
    def gate_host_playbook(igniter) do
      generated? =
        Enum.any?(candidates(igniter), fn path ->
          Path.basename(path) == "site.yml" and
            igniter |> read(path) |> elem(1) |> String.starts_with?(@generated)
        end)

      if generated?,
        do: gate(igniter, ~s|{:"host playbook", Mix.Tasks.Lagrange.Host.Playbook}|),
        else: igniter
    end

    # Adds the restated-deps check to the product's `precommit` gate (`platform/FR-105`).
    @doc false
    @spec gate_restated_deps(Igniter.t()) :: Igniter.t()
    def gate_restated_deps(igniter),
      do: gate(igniter, ~s|{:"restated deps", LagrangeGen.RestatedDeps.Check}|)

    @removed %{
      lagrange_platform: ~w(lagrange_kernel lagrange_billing lagrange_storage lagrange_resource)a
    }

    # Replaces each dependency on a removed compatibility package in `mix.exs` and
    # `apps/*/mix.exs` with the packages it re-exported that the file does not list,
    # each a copy of the removed line under its own name (`platform/FR-125`).
    @doc false
    @spec replace_removed_packages(Igniter.t()) :: Igniter.t()
    def replace_removed_packages(igniter) do
      for path <- mix_files(igniter), reduce: igniter do
        igniter ->
          Igniter.update_elixir_file(igniter, path, fn zipper ->
            listed = listed_deps(Zipper.node(zipper))
            {:ok, Zipper.traverse(zipper, &replace_dep(&1, listed))}
          end)
      end
    end

    defp mix_files(igniter) do
      paths =
        if igniter.assigns[:test_mode?],
          do: Map.keys(igniter.assigns[:test_files]),
          else: Path.wildcard("mix.exs") ++ Path.wildcard(Path.join(["apps", "*", "mix.exs"]))

      paths |> Enum.filter(&(&1 =~ ~r{^(apps/[^/]+/)?mix\.exs$})) |> Enum.sort()
    end

    defp listed_deps(ast) do
      {_ast, listed} = Macro.prewalk(ast, [], &{&1, [dep_name(&1) | &2]})
      listed
    end

    defp replace_dep(zipper, listed) do
      node = Zipper.node(zipper)

      case Map.fetch(@removed, dep_name(node)) do
        {:ok, packages} ->
          copies = for package <- packages, package not in listed, do: rename_dep(node, package)
          place_copies(zipper, copies)

        :error ->
          zipper
      end
    end

    defp place_copies(zipper, []), do: Zipper.remove(zipper)

    defp place_copies(zipper, [first | rest]),
      do:
        rest
        |> Enum.reverse()
        |> Enum.reduce(Zipper.replace(zipper, first), &Zipper.insert_right(&2, &1))

    defp rename_dep(node, package) do
      old = dep_name(node)

      Macro.prewalk(node, fn
        ^old ->
          package

        text when is_binary(text) ->
          String.replace(text, Atom.to_string(old), Atom.to_string(package))

        other ->
          other
      end)
    end

    defp dep_name({:__block__, _meta, [{{:__block__, _, [name]}, _opts}]}) when is_atom(name),
      do: name

    defp dep_name({:{}, _meta, [{:__block__, _, [name]} | _]}) when is_atom(name), do: name
    defp dep_name(_node), do: nil

    @runtime ~w(lagrange_kernel lagrange_resource lagrange_payments lagrange_billing
                lagrange_storage lagrange_engine lagrange_model_access lagrange_observability
                lagrange_hosting lagrange_web_kit lagrange_admin_kit)a
    @env {{:__block__, [format: :keyword], [:env]},
          {{:., [], [{:__aliases__, [], [:Mix]}, :env]}, [], []}}

    @doc false
    @spec runtime_packages() :: [atom()]
    def runtime_packages, do: @runtime

    # Adds `env: Mix.env()` to each dependency on a runtime package in `mix.exs`
    # and `apps/*/mix.exs` that has no `env:` (`testing/FR-1464`).
    @doc false
    @spec runtime_deps_env(Igniter.t()) :: Igniter.t()
    def runtime_deps_env(igniter) do
      for path <- mix_files(igniter), reduce: igniter do
        igniter ->
          Igniter.update_elixir_file(igniter, path, fn zipper ->
            {:ok, Zipper.traverse(zipper, &with_env/1)}
          end)
      end
    end

    defp with_env(zipper) do
      node = Zipper.node(zipper)

      case dep_name(node) in @runtime and env_added(node) do
        false -> zipper
        ^node -> zipper
        added -> Zipper.replace(zipper, added)
      end
    end

    defp env_added({:__block__, meta, [{name, opts}]}) when is_list(opts),
      do: {:__block__, meta, [{name, env_in(opts)}]}

    defp env_added({:__block__, meta, [{name, {:__block__, _, [version]} = requirement}]})
         when is_binary(version),
         do: {:{}, meta, [name, requirement, [@env]]}

    defp env_added({:{}, meta, [name, requirement, opts]}) when is_list(opts),
      do: {:{}, meta, [name, requirement, env_in(opts)]}

    defp env_added(node), do: node

    defp env_in(opts) do
      if Enum.any?(opts, &match?({{:__block__, _, [:env]}, _value}, &1)),
        do: opts,
        else: opts ++ [@env]
    end

    @doc """
    Adds the encapsulated-libraries check to the product's `mix precommit`
    gate, so a reference to `ExSandbox` or `AshSandbox` outside the platform
    fails it (`platform/FR-132`).
    """
    @spec gate_encapsulated(Igniter.t()) :: Igniter.t()
    def gate_encapsulated(igniter),
      do: gate(igniter, ~s|{:"encapsulated libraries", LagrangeGen.Encapsulated.Check}|)

    @fetch_locked """
    # A fresh checkout's first run fetches what `mix.lock` names and the deps
    # directory lacks, in the alias's env (`testing/FR-1009`).
    defp fetch_locked(_args) do
      deps = Mix.Project.deps_path()
      locked = Map.keys(Mix.Dep.Lock.read())

      if Enum.any?(locked, &(not File.dir?(Path.join(deps, Atom.to_string(&1))))),
        do: Mix.Task.run("deps.get")
    end
    """

    # Defines `fetch_locked/1` in `mix.exs` and starts the `test`, `precommit`
    # and `prepush` aliases with it, adding a `test` alias when there is none
    # (`testing/FR-1009`).
    @doc false
    @spec fetch_locked(Igniter.t()) :: Igniter.t()
    def fetch_locked(igniter) do
      if Igniter.exists?(igniter, "mix.exs") do
        igniter
        |> Igniter.update_elixir_file("mix.exs", &define_fetch_locked/1)
        |> Igniter.Project.TaskAliases.add_alias(:test, "test")
        |> then(fn igniter ->
          for name <- [:test, :precommit, :prepush], reduce: igniter do
            igniter ->
              Igniter.Project.TaskAliases.modify_existing_alias(igniter, name, &fetch_first/1)
          end
        end)
      else
        igniter
      end
    end

    defp define_fetch_locked(zipper) do
      with :error <- Igniter.Code.Function.move_to_defp(zipper, :fetch_locked, 1),
           {:ok, module} <- Igniter.Code.Module.move_to_defmodule(zipper),
           {:ok, body} <- Igniter.Code.Common.move_to_do_block(module) do
        {:ok, Igniter.Code.Common.add_code(body, @fetch_locked)}
      else
        _defined -> {:ok, zipper}
      end
    end

    defp fetch_first(zipper) do
      step = "&fetch_locked/1"

      if Igniter.Code.List.list?(zipper) do
        Igniter.Code.List.prepend_new_to_list(
          zipper,
          Sourceror.parse_string!(step),
          fn zipper, _step -> Sourceror.to_string(Zipper.node(zipper)) == step end
        )
      else
        list = "[#{step}, #{Sourceror.to_string(zipper.node)}]"
        {:ok, Igniter.Code.Common.replace_code(zipper, Sourceror.parse_string!(list))}
      end
    end

    defp gate(igniter, entry) do
      if Igniter.exists?(igniter, ".gatehouse.exs"),
        do: Igniter.update_elixir_file(igniter, ".gatehouse.exs", &gate_step(&1, entry)),
        else: igniter
    end

    defp gate_step(zipper, entry) do
      entry = Sourceror.parse_string!(entry)

      with {:ok, gates} <- Igniter.Code.Keyword.get_key(zipper, :gates),
           {:ok, precommit} <- Igniter.Code.Keyword.get_key(gates, :precommit),
           {:ok, updated} <-
             Igniter.Code.List.append_new_to_list(
               precommit,
               entry,
               &(Sourceror.to_string(Sourceror.Zipper.node(&1)) == Sourceror.to_string(&2))
             ) do
        {:ok, updated}
      else
        _no_precommit_list -> {:ok, zipper}
      end
    end

    @doc """
    Names in each product's `extensions` section the default extensions it
    does not register as its `leaves_out` (`platform/FR-072`), so the product
    keeps running without them and the boot stops warning, and lists them in a
    notice. A section that states `leaves_out` already stays as it is. Only a
    module a `lib/` source defines counts as a product.
    `defaults` is the installed default extensions unless given.
    """
    @spec leave_out_defaults(Igniter.t(), [module()] | nil) :: Igniter.t()
    def leave_out_defaults(igniter, defaults \\ nil) do
      defaults = defaults || installed_defaults()

      {igniter, products} = products(igniter)

      for product <- products, reduce: igniter do
        igniter ->
          with {:found, {:ok, {igniter, _source, _zipper}}} <-
                 {:found, Igniter.Project.Module.find_module(igniter, product)},
               {:ok, igniter, _module, {registered, false}} <-
                 Spark.Igniter.find(igniter, product, &extensions_section/2),
               [_ | _] = omitted <- Enum.reject(defaults, &(inspect(&1) in registered)) do
            igniter
            |> Spark.Igniter.set_option(
              product,
              [:extensions, :leaves_out],
              Sourceror.parse_string!(inspect(omitted))
            )
            |> Igniter.add_notice(
              "#{inspect(product)} names in its `leaves_out` the default extensions it does " <>
                "not register: #{Enum.map_join(omitted, ", ", &inspect/1)}. Register any it needs."
            )
          else
            {:found, {:error, igniter}} ->
              Igniter.add_notice(
                igniter,
                "#{inspect(product)} could not be read, so its `leaves_out` stays as it is."
              )

            {:error, igniter} ->
              igniter

            {:ok, igniter, _module, _stated} ->
              igniter

            [] ->
              Igniter.add_notice(
                igniter,
                "#{inspect(product)} registers every default extension, so it needs no `leaves_out`."
              )
          end
      end
    end

    @locale_names %{"ru" => "Russian", "zh" => "Chinese"}

    @doc """
    Writes a `locales` section into each product that has none, declaring the
    languages its `priv/gettext` catalogues hold (`accounts/FR-010`), so a
    product that served them before languages were declared keeps serving
    them. A language whose names the platform does not know is left to a
    notice. `codes` is the catalogue directories found unless given.
    """
    @spec declare_locales(Igniter.t(), [String.t()] | nil) :: Igniter.t()
    def declare_locales(igniter, codes \\ nil) do
      codes = (codes || catalogue_locales()) |> Enum.reject(&(&1 == "en")) |> Enum.uniq()
      {known, unknown} = codes |> Enum.sort() |> Enum.split_with(&Map.has_key?(@locale_names, &1))
      {igniter, products} = products(igniter)

      for product <- products, codes != [], reduce: igniter do
        igniter ->
          case Spark.Igniter.find(igniter, product, &locales_section/2) do
            {:ok, igniter, _module, _section} ->
              igniter

            {:error, igniter} ->
              igniter |> add_locales(product, known) |> notice_locales(product, unknown)
          end
      end
    end

    defp locales_section(_module, zipper),
      do: Igniter.Code.Function.move_to_function_call_in_current_scope(zipper, :locales, 1)

    defp add_locales(igniter, _product, []), do: igniter

    defp add_locales(igniter, product, codes) do
      lines =
        Enum.map_join(codes, "\n", fn code ->
          english = Map.fetch!(@locale_names, code)
          name = Gettext.with_locale(Lagrange.Accounts.Gettext, code, fn -> own_name(code) end)
          "  locale(:#{code}, name: #{inspect(name)}, english: #{inspect(english)})"
        end)

      Igniter.Project.Module.find_and_update_module!(igniter, product, fn zipper ->
        {:ok, Igniter.Code.Common.add_code(zipper, "locales do\n#{lines}\nend")}
      end)
    end

    defp own_name("ru"), do: dgettext("locales", "Russian")
    defp own_name("zh"), do: dgettext("locales", "Chinese")

    defp notice_locales(igniter, _product, []), do: igniter

    defp notice_locales(igniter, product, codes) do
      Igniter.add_notice(
        igniter,
        "#{inspect(product)} has catalogues for #{Enum.join(codes, ", ")}: declare each in its " <>
          "`locales` section as `locale(:code, name: ..., english: ...)` to keep offering it."
      )
    end

    defp catalogue_locales do
      roots =
        if apps = Mix.Project.config()[:apps_path], do: [Path.join(apps, "*"), "."], else: ["."]

      roots
      |> Enum.flat_map(&Path.wildcard(Path.join(&1, "priv/gettext/*/LC_MESSAGES")))
      |> Enum.map(&(&1 |> Path.dirname() |> Path.basename()))
    end

    @doc "Each module a `lib/` source defines that uses `Lagrange.Product`."
    @spec products(Igniter.t()) :: {Igniter.t(), [module()]}
    def products(igniter) do
      {igniter, products} =
        Igniter.Project.Module.find_all_matching_modules(igniter, fn _module, zipper ->
          match?({:ok, _}, Igniter.Code.Module.move_to_use(zipper, Lagrange.Product))
        end)

      {igniter, Enum.filter(products, &lib_module?(igniter, &1))}
    end

    defp lib_module?(igniter, module) do
      igniter.rewrite
      |> Rewrite.sources()
      |> Enum.filter(&(&1.path =~ ~r{(^|/)lib/.+\.ex$}))
      |> Enum.filter(&(Rewrite.Source.get(&1, :content) =~ "Lagrange.Product"))
      |> Enum.any?(fn source ->
        zipper = source |> Rewrite.Source.get(:quoted) |> Zipper.zip()
        match?({:ok, _}, Igniter.Code.Module.move_to_defmodule(zipper, module))
      end)
    end

    defp extensions_section(_module, zipper) do
      with {:ok, zipper} <-
             Igniter.Code.Function.move_to_function_call_in_current_scope(zipper, :extensions, 1),
           {:ok, body} <- Igniter.Code.Common.move_to_do_block(zipper) do
        stated? =
          match?(
            {:ok, _},
            Igniter.Code.Function.move_to_function_call_in_current_scope(body, :leaves_out, 1)
          )

        {_body, registered} =
          Macro.prewalk(Zipper.node(body), [], fn
            {:extension, _, [{:__aliases__, _, parts} | _]} = node, acc ->
              {node, [Enum.map_join(parts, ".", &Atom.to_string/1) | acc]}

            node, acc ->
              {node, acc}
          end)

        {:ok, {registered, stated?}}
      end
    end

    defp installed_defaults do
      for {app, _path} <- Mix.Project.deps_paths(), do: Application.load(app)
      Lagrange.Platform.Config.installed_extensions(:default)
    end

    defp pins(text), do: text |> String.split("\n") |> Enum.map(&pin/1) |> Enum.reject(&is_nil/1)

    defp pin(line) do
      case Regex.run(Regex.compile!(LagrangeHost.Playbook.pin_line()), line) do
        [_line, key, value] -> {key, value}
        nil -> nil
      end
    end

    defp read(igniter, path) do
      if Igniter.exists?(igniter, path) do
        igniter = Igniter.include_existing_file(igniter, path)
        {igniter, igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)}
      else
        {igniter, ""}
      end
    end

    defp rewrite(content, rewrites) do
      Enum.reduce(rewrites, content, fn
        {pattern, replacement}, content -> Regex.replace(pattern, content, replacement)
        rewrite, content -> rewrite.(content)
      end)
    end

    defp candidates(igniter) do
      if igniter.assigns[:test_mode?],
        do: igniter.assigns[:test_files] |> Map.keys() |> Enum.sort(),
        else:
          Enum.flat_map(
            ~w(services.env mix.exs ops/host/*.env ops/caddy/Caddyfile ops/ansible/**/*.{yml,yaml,j2,ini}),
            &Path.wildcard/1
          )
    end

    @doc """
    Moves each of `keys` from `:lagrange_platform` to `app` wherever the two
    stand side by side: `config`, `Application.*_env` and tuples naming the
    key's place, and a `config :lagrange_platform` list holding moved keys only.
    """
    @spec move_config(Igniter.t(), [module() | atom()], atom()) :: Igniter.t()
    def move_config(igniter, keys, app) do
      names = MapSet.new(keys, &inspect/1)
      update_sources(igniter, &Zipper.update(&1, fn node -> move(node, names, app) end))
    end

    @doc false
    @spec remove_config(Igniter.t(), atom()) :: Igniter.t()
    def remove_config(igniter, key), do: update_sources(igniter, &drop_key(&1, key))

    defp ancestor?(checkout, commit, ref) do
      case System.cmd("git", ["-C", checkout, "merge-base", "--is-ancestor", commit, ref],
             stderr_to_stdout: true
           ) do
        {_out, 0} -> true
        {_out, 1} -> false
        _unknown -> nil
      end
    end

    defp include_sources(igniter) do
      if igniter.assigns[:test_mode?] do
        include_test_files(igniter)
      else
        apps =
          Map.values(Mix.Project.apps_paths() || %{}) ++ Path.wildcard(Path.join("apps", "*"))

        apps = Enum.map(Enum.uniq(apps), &Path.join(&1, "{lib,test,config}/**/*.{ex,exs}"))
        folders = Igniter.Project.IgniterConfig.get(igniter, :source_folders)

        globs =
          Enum.map(folders, &Path.join(&1, "**/*.{ex,exs}")) ++ ["{test,config}/**/*.{ex,exs}"]

        read_sources(igniter, globs ++ apps)
      end
    end

    # Igniter's own test glob skips a project below a dot folder.
    defp include_test_files(igniter) do
      if igniter.assigns[:private][:included_all_elixir_files?],
        do: igniter,
        else:
          igniter
          |> Igniter.include_glob(GlobEx.compile!("**/*.*", match_dot: true))
          |> Igniter.include_all_elixir_files()
    end

    # `platform/FR-373`
    defp read_sources(igniter, globs) do
      paths =
        globs
        |> Enum.flat_map(&Path.wildcard/1)
        |> Enum.uniq()
        |> Enum.reject(&(Rewrite.has_source?(igniter.rewrite, &1) or &1 in igniter.rms))

      {sources, unparsed} =
        paths
        |> Task.async_stream(&read_source(igniter.rewrite, &1),
          max_concurrency: System.schedulers_online(),
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, read} -> read end)
        |> Enum.split_with(&is_struct(&1, Rewrite.Source))

      if unparsed != [],
        do:
          Mix.raise(
            "lagrange upgrade: #{length(unparsed)} product files do not parse; fix them and run it again:\n" <>
              Enum.map_join(unparsed, "\n", fn {path, why} -> "  #{path}: #{why}" end)
          )

      %{igniter | rewrite: Enum.reduce(sources, igniter.rewrite, &Rewrite.put!(&2, &1))}
    end

    defp read_source(rewrite, path) do
      {filetype, opts} = Rewrite.extension_for_file(rewrite, path)
      filetype.read!(path, opts)
    rescue
      error -> {path, error |> Exception.message() |> String.split("\n") |> hd()}
    end

    defp update_sources(igniter, visit) do
      igniter = include_sources(igniter)

      for source <- Rewrite.sources(igniter.rewrite),
          path = Rewrite.Source.get(source, :path),
          String.ends_with?(path, [".ex", ".exs"]),
          reduce: igniter do
        igniter -> Igniter.update_elixir_file(igniter, path, &{:ok, Zipper.traverse(&1, visit)})
      end
    end

    defp move({:__block__, meta, [{left, right}]}, names, app),
      do: {:__block__, meta, [List.to_tuple(moved([left, right], names, app))]}

    defp move({form, meta, args}, names, app) when is_list(args),
      do: {form, meta, moved(args, names, app)}

    defp move(node, _names, _app), do: node

    defp moved([{:__block__, meta, [:lagrange_platform]}, key | rest], names, app) do
      if moved_key?(key, names),
        do: [{:__block__, meta, [app]}, key | rest],
        else: [{:__block__, meta, [:lagrange_platform]} | moved([key | rest], names, app)]
    end

    defp moved([node | rest], names, app), do: [node | moved(rest, names, app)]
    defp moved([], _names, _app), do: []

    defp moved_key?([_ | _] = pairs, names),
      do:
        Enum.all?(pairs, &match?({_key, _value}, &1)) and
          Enum.all?(pairs, &moved_key?(elem(&1, 0), names))

    defp moved_key?(key, names), do: MapSet.member?(names, name(key))

    defp name({:__aliases__, _meta, parts}), do: Enum.map_join(parts, ".", &Atom.to_string/1)
    defp name({:__block__, _meta, [key]}) when is_atom(key), do: inspect(key)
    defp name(_node), do: nil

    defp drop_key(
           %Zipper{
             node:
               {:config, _, [{:__block__, _, [:lagrange_platform]}, {:__block__, _, [key]}, _]}
           } = zipper,
           key
         ),
         do: Zipper.remove(zipper)

    defp drop_key(
           %Zipper{node: {:config, meta, [{:__block__, _, [:lagrange_platform]} = app, pairs]}} =
             zipper,
           key
         ) do
      case pairs do
        [_ | _] ->
          case Enum.reject(pairs, &match?({{:__block__, _, [^key]}, _}, &1)) do
            ^pairs -> zipper
            [] -> Zipper.remove(zipper)
            kept -> Zipper.replace(zipper, {:config, meta, [app, kept]})
          end

        _other ->
          zipper
      end
    end

    defp drop_key(zipper, _key), do: zipper
  end
end
