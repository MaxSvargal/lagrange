defmodule Lagrange.Storage.OneGitCallSiteTest do
  @moduledoc """
  The platform runs git in exactly
  one module, and `Lagrange.Storage.Repository` is that module.

  ## Why this is a search and not a review note

  Confinement -- `cd:` a path `Confinement` has passed, and `@confining_env`
  pinning the host's git config off -- must hold for *every* invocation. A
  second `System.cmd("git", ...)` elsewhere does not fail; it works, with the
  developer's `~/.gitconfig`, in whatever directory it was handed. Absence is
  what has to be checked, and only a search can check absence.

  ## What counts as running git

  `System.cmd/3`, `System.shell/2`, `:os.cmd/1` and a spawned port all reach the
  binary, so the fragments below name the ways rather than the one way. The
  check matches on text; a new caller routes through `Repository` rather than
  earning an exception here.

  mutant: `System.cmd("git", ["status"], cd: root)` added to `Lagrange.Storage.Filesystem` -> red, naming the file and fragment.
  """
  use ExUnit.Case, async: true
  # guards: lint: only Lagrange.Storage.Repository runs git

  @root Path.join(__DIR__, "../../../../..") |> Path.expand()

  # The web layer is scanned too, though the task names `apps/acme/lib`. It is
  # a strict superset, it costs nothing, and a LiveView that shells out to git
  # to render a history list is a likelier second call site than a domain
  # module is.
  @scanned_apps ~w(acme acme_web)

  @the_one_call_site "packages/lagrange_storage/lib/lagrange/storage/repository.ex"

  @ways_to_run_git [
    ~r/System\.cmd\(\s*"git"/,
    ~r/System\.shell\(\s*"[^"]*\bgit\b/,
    ~r/:os\.cmd\(\s*[~'"][^)]*\bgit\b/,
    ~r/:spawn_executable[^)]*\bgit\b/
  ]

  # Dev tooling that runs git on the developer's own checkout, never on a
  # tenant's workspace, which is what `Confinement` guards.
  # The coding loop's one git module works the product's own checkout too,
  # as do the two lint tasks that read the developer's diff: the migration
  # check against `main` and the examples lint against `HEAD`, and the host
  # source that checks out the operator's Lagrange at the ref a converge names, and the
  # host trunk that merges the serving release into the operator's checkout,
  # and the role-renames lint that compares the developer's diff with its base.
  @tooling ~w(packages/lagrange_gen/ packages/gatehouse/ packages/gatehouse_openspec/ packages/gatehouse_seat/ packages/lagrange_host/lib/mix/ packages/lagrange_host/lib/lagrange_host/molecule.ex packages/lagrange_host/lib/lagrange_host/source.ex packages/lagrange_host/lib/lagrange_host/trunk.ex packages/lagrange_host/lib/lagrange_host/role_renames.ex packages/lagrange_kernel/lib/lagrange/product/upgrade.ex packages/lagrange_loop/lib/lagrange/loop/git.ex packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.check.ex packages/lagrange_engine/lib/mix/tasks/lagrange.engine.lint.examples.ex)

  defp source_files do
    Enum.flat_map(@scanned_apps, fn app ->
      Path.wildcard(Path.join([@root, "apps", app, "lib", "**", "*.ex"]))
    end) ++
      Enum.reject(
        Path.wildcard(Path.join([@root, "packages", "*", "lib", "**", "*.ex"])),
        &String.starts_with?(Path.relative_to(&1, @root), @tooling)
      )
  end

  # Prose about the forbidden fragments is not a call site -- this file's own
  # moduledoc would match. Comments and the leading `@moduledoc` heredoc come
  # out before the search, the way `Lagrange.Accounts.NoHandwrittenAuthTest` does
  # it for the same reason.
  defp code_of(path) do
    source = File.read!(path)

    source
    |> String.split(~s("""), parts: 3)
    |> case do
      [_before, _moduledoc, rest] -> rest
      _ -> source
    end
    |> String.split("\n")
    |> Enum.reject(&(&1 |> String.trim_leading() |> String.starts_with?("#")))
    |> Enum.join("\n")
  end

  defp call_sites do
    for path <- source_files(),
        code = code_of(path),
        pattern <- @ways_to_run_git,
        Regex.match?(pattern, code),
        do: {Path.relative_to(path, @root), pattern}
  end

  @tag subject: "Lagrange.Storage.Repository/search-find-call-site-finds"
  test "the search can find a call site, and finds the one that is supposed to be there" do
    found = call_sites() |> Enum.map(fn {path, _pattern} -> path end)

    assert @the_one_call_site in found,
           """
           The search found no git invocation in #{@the_one_call_site}.

           That module is where the platform runs git. If the search cannot
           see it, the search is broken -- not the code -- and the assertion
           below has been passing over nothing.
           """
  end

  @tag subject: "Lagrange.Storage.Repository/module-outside-acme-storage-repository"
  test "no module outside Lagrange.Storage.Repository runs git" do
    strays = for {path, pattern} <- call_sites(), path != @the_one_call_site, do: {path, pattern}

    assert strays == [],
           """
           git is invoked outside `Lagrange.Storage.Repository`:

           #{Enum.map_join(strays, "\n", fn {path, pattern} -> "  #{path}: #{inspect(pattern)}" end)}

           D8: every invocation runs with `cd:` a path `Lagrange.Storage.Confinement`
           has passed and with the host's git configuration pinned off. A call
           site elsewhere gets neither. Route the work through
           `Lagrange.Storage.Repository` instead.
           """
  end
end
