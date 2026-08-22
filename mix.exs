defmodule Axonn.Umbrella.MixProject do
  use Mix.Project

  def project do
    [
      apps_path: "apps",
      version: "0.1.0",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases(),
      usage_rules: usage_rules(),
      listeners: [Phoenix.CodeReloader]
    ]
  end

  def cli do
    [
      preferred_envs: [precommit: :test, verify: :test]
    ]
  end

  # Dependencies can be Hex packages:
  #
  #   {:mydep, "~> 0.3.0"}
  #
  # Or git/path repositories:
  #
  #   {:mydep, git: "https://github.com/elixir-lang/mydep.git", tag: "0.1.0"}
  #
  # Type "mix help deps" for more examples and options.
  #
  # Dependencies listed here are available only for this project
  # and cannot be accessed from applications inside the apps/ folder.
  defp deps do
    [
      {:ecto, "~> 3.0"},
      {:ash_postgres, "~> 2.0"},
      {:ash, "~> 3.0"},
      {:usage_rules, "~> 1.0", only: [:dev]},
      # Required to run "mix format" on ~H/.heex files from the umbrella root
      {:phoenix_live_view, ">= 0.0.0"},
      # Same reason, for Spark DSL files. `017` T001 switched `apps/axonn` to
      # `Spark.Formatter`, which raises without `sourceror` -- and `mix precommit`
      # declares `preferred_envs: [precommit: :test]`, where the root had none
      # (`usage_rules` is `:dev` only; `igniter` lives in `apps/axonn`).
      #
      # ⚠️ It stayed hidden because plain `mix format` skips files its manifest
      # already records, so a warm cache passes. Any edit to a Spark DSL file, or
      # a fresh checkout, made `mix precommit` fail on `format` **before running a
      # single test** -- measured 5/5, and not intermittent.
      {:sourceror, ">= 0.0.0", only: [:dev, :test]}
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  #
  # Aliases listed here are available only for this project
  # and cannot be accessed from applications inside the apps/ folder.
  defp aliases do
    [
      # run `mix setup` in all child apps
      setup: ["cmd mix setup"],
      precommit: [
        "compile --warnings-as-errors",
        "deps.unlock --unused",
        "format",
        # Closes TODO(SYNC_CHECK_III) in openspec/constitution.md. Principle
        # III's exclusivity clause -- the DSL is the source of truth for
        # structure, prose carries only the residue -- was review-enforced
        # until this line existed, which the constitution's own Mechanism Rule
        # rates as the weaker form.
        "openspec.ash.sync --check",
        "test"
      ],

      # T0: the deterministic floor the agent loop gates on every iteration.
      #
      # Two deliberate differences from `precommit`, both because this is a
      # GATE rather than a convenience:
      #
      #   * `format --check-formatted`, not bare `format`. `format` REWRITES
      #     files rather than failing, so as a loop gate it would silently
      #     correct unformatted agent output and then report a pass it did not
      #     earn.
      #   * `deps.unlock --check-unused`, not `--unused`. Same reason: the
      #     latter mutates mix.lock, the former fails on it.
      #
      # Deliberately NOT here: credo. There is no `.credo.exs` in this repo, so
      # `mix credo` would run against defaults and emit noise the loop would
      # treat as signal. Adding credo is its own change, starting with a config.
      verify: [
        "compile --warnings-as-errors",
        "format --check-formatted",
        "deps.unlock --check-unused",
        "openspec.ash.sync --check"
      ]
    ]
  end

  defp usage_rules do
    # Example for those using claude.
    [
      file: "CLAUDE.md",
      # rules to include directly in CLAUDE.md
      usage_rules: [
        {:ash, link: :at},
        # inlined by default
        {:phoenix, link: :at},
        # 017 T007. Identity and the membership audit trail.
        #
        # `ash_authentication_phoenix` is deliberately absent: it ships no
        # `usage-rules.md` (checked in `deps/` at 2.17.2), and this list is the
        # source of truth -- naming a package that publishes nothing puts an
        # empty section in CLAUDE.md and hides that there is nothing to read.
        # Its DSL is still covered, through the `ash-framework` skill's
        # `~r/^ash_/` below.
        {:ash_authentication, link: :at},
        {:ash_events, link: :at},
        :elixir,
        :otp,
        "usage_rules:all"
      ],
      skills: [
        location: ".claude/skills",
        # build skills that combine multiple usage rules
        build: [
          "ash-framework": [
            # The description tells people how to use this skill.
            description:
              "Use this skill working with Ash Framework or any of its extensions. Always consult this when making any domain changes, features or fixes.",
            # Include all Ash dependencies
            usage_rules: [:ash, ~r/^ash_/]
          ],
          "phoenix-framework": [
            description:
              "Use this skill working with Phoenix Framework. Consult this when working with the web layer, controllers, views, liveviews etc.",
            # Include all Phoenix dependencies
            usage_rules: [:phoenix, ~r/^phoenix_/]
          ]
        ]
      ]
    ]
  end
end
