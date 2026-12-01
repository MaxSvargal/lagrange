defmodule Lagrange.Hosting.DomainTest do
  @moduledoc "Every action of `Lagrange.Hosting`, derived from its declarations (`verification/FR-059`)."
  use Lagrange.Examples.Domain,
    domain: Lagrange.Hosting,
    skip: [
      {{Lagrange.Hosting.ApplicationSecret, :declare},
       "answers {:invalid, :name}: the name it derives breaks its `match:` pattern"},
      {{Lagrange.Hosting.ApplicationSecret, :put},
       "answers {:invalid, :name}: the name it derives breaks its `match:` pattern"},
      {{Lagrange.Hosting.ApplicationSetting, :declare},
       "answers {:invalid, :name}: the name it derives breaks its `match:` pattern"},
      # The actions the kit cannot build fail the run unless named here (kit-verify-1201 F7); no
      # test of the package runs them yet, so each reason says so.
      {{Lagrange.Hosting.ApplicationSecret, :read},
       "seeding it draws a :name its `match:` pattern refuses (the kit's generator ignores " <>
         "`match:`); no hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Hosting.ApplicationSecret, :for_project},
       "seeding it draws a :name its `match:` pattern refuses (the kit's generator ignores " <>
         "`match:`); no hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Hosting.ApplicationSecret, :remove},
       "seeding it draws a :name its `match:` pattern refuses (the kit's generator ignores " <>
         "`match:`); no hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Hosting.ApplicationSecret, :for_install},
       "seeding it draws a :name its `match:` pattern refuses (the kit's generator ignores " <>
         "`match:`); no hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Hosting.ApplicationSetting, :read},
       "seeding it draws a :name its `match:` pattern refuses (the kit's generator ignores " <>
         "`match:`); no hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Hosting.ApplicationSetting, :for_project},
       "seeding it draws a :name its `match:` pattern refuses (the kit's generator ignores " <>
         "`match:`); no hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Hosting.ApplicationSetting, :put},
       "seeding it draws a :name its `match:` pattern refuses (the kit's generator ignores " <>
         "`match:`); no hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Hosting.ApplicationSettingChange, :record},
       "seeding its setting draws a :name the setting's `match:` pattern refuses (the kit's " <>
         "generator ignores `match:`); no hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Hosting.Beam.GatewaySample, :prune_expired},
       "a generic action of a prune schedule with no tenant, policy or transition to derive; " <>
         "no hand test yet (report-what-the-kit-could-not-check)"},
      {{Lagrange.Hosting.Beam.SandboxSample, :prune_expired},
       "a generic action of a prune schedule with no tenant, policy or transition to derive; " <>
         "no hand test yet (report-what-the-kit-could-not-check)"}
    ]
end
