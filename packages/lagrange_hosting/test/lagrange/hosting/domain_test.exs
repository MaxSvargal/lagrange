defmodule Lagrange.Hosting.DomainTest do
  @moduledoc "Every action of `Lagrange.Hosting`, derived from its declarations (`verification/FR-059`)."
  use Lagrange.Examples.Domain,
    domain: Lagrange.Hosting,
    product: Lagrange.Hosting.Test.ExamplesProduct,
    skip:
      [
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
           "no hand test yet (report-what-the-kit-could-not-check)"},
        # The cells below ran first when the kit stopped skipping unpinned member refusals and the
        # member came to act through `Lagrange.Hosting.Actor`; each names why the kit cannot
        # decide it. No hand test runs them yet (report-what-the-kit-could-not-check).
        {{Lagrange.Hosting.ApplicationSettingChange, :read},
         "seeding its setting draws a :name the setting's `match:` pattern refuses (the kit's " <>
           "generator ignores `match:`); no hand test yet (report-what-the-kit-could-not-check)"},
        {{Lagrange.Hosting.Beam.Gateway, :mark_available},
         "the kit draws hardening_available false, and the action refuses to admit a gateway " <>
           "that cannot enforce confinement; no hand test yet (report-what-the-kit-could-not-check)"},
        {{Lagrange.Hosting.Deployment, :advance},
         "the kit asks for the state :example, which no transition of the action reaches; " <>
           "no hand test yet (report-what-the-kit-could-not-check)"},
        {{Lagrange.Hosting.SandboxRecord, :mark_failed},
         "the kit draws the failure_reason :example, outside the atom's `one_of:`; " <>
           "no hand test yet (report-what-the-kit-could-not-check)"},
        {{Lagrange.Hosting.SandboxRecord, :mark_running},
         "a running sandbox needs a recorded address (003-FR-022) the kit's input leaves out; " <>
           "no hand test yet (report-what-the-kit-could-not-check)"}
      ] ++
        for(
          action <- [:pin_artifact, :record_missing_extensions, :record_proof],
          do:
            {{Lagrange.Hosting.Environment, action},
             "the kit seeds an on_demand environment without the idle timeout it needs; " <>
               "no hand test yet (report-what-the-kit-could-not-check)"}
        ) ++
        for(
          subject <- [
            {Lagrange.Hosting.HostRequest, :allow},
            {Lagrange.Hosting.HostRequest, :dismiss},
            {Lagrange.Hosting.HostRequest, :record},
            {Lagrange.Hosting.Installation, :record},
            {Lagrange.Hosting.NetworkGrant, :grant},
            {Lagrange.Hosting.NextStepOffer, :record},
            {Lagrange.Hosting.PaymentConnection, :connect}
          ],
          do:
            {subject,
             "its project_ref must name a project, which the kit does not seed (no such project); " <>
               "no hand test yet (report-what-the-kit-could-not-check)"}
        ) ++
        for(
          {resource, action} <- [
            {Lagrange.Hosting.Artifact, :for_project},
            {Lagrange.Hosting.Attachment, :due},
            {Lagrange.Hosting.Attachment, :for_holder},
            {Lagrange.Hosting.Attachment, :occupant},
            {Lagrange.Hosting.Deployment, :finished_for},
            {Lagrange.Hosting.Deployment, :history},
            {Lagrange.Hosting.Deployment, :in_flight_for},
            {Lagrange.Hosting.Deployment, :last_finished_for},
            {Lagrange.Hosting.Deployment, :replacing_in_place},
            {Lagrange.Hosting.HostRequest, :for_project},
            {Lagrange.Hosting.HostRequest, :open_for_project},
            {Lagrange.Hosting.Installation, :for_project},
            {Lagrange.Hosting.NetworkGrant, :for_project},
            {Lagrange.Hosting.NextStepOffer, :for_project},
            {Lagrange.Hosting.PaymentConnection, :for_project},
            {Lagrange.Hosting.PendingContraction, :outstanding_for_environment}
          ],
          do:
            {{resource, action, :another_tenant},
             "the read's drawn arguments match no seeded row, so the member's own read finds " <>
               "none and another tenant's empty read proves nothing; no hand test yet " <>
               "(report-what-the-kit-could-not-check)"}
        ) ++
        for(
          action <- [:record_restore, :record_start],
          do:
            {{Lagrange.Hosting.Attachment, action, :another_tenant},
             "another tenant's call ends in Ash's unknown error :rollback, not a refusal; " <>
               "no hand test yet (report-what-the-kit-could-not-check)"}
        ) ++
        for(
          {resource, action} <- [
            {Lagrange.Hosting.Attachment, :finish_release},
            {Lagrange.Hosting.Attachment, :note_release_failure},
            {Lagrange.Hosting.Attachment, :record_restore},
            {Lagrange.Hosting.Attachment, :record_sandbox},
            {Lagrange.Hosting.Attachment, :record_start},
            {Lagrange.Hosting.Attachment, :take_up},
            {Lagrange.Hosting.Deployment, :mark_in_place},
            {Lagrange.Hosting.PaymentConnection, :record_webhook}
          ],
          do:
            {{resource, action, :missing_row},
             "the owner check runs as the atomic update's filter, so a missing row answers " <>
               ":not_found (a stale record) where the kit expects :forbidden for an isolated " <>
               "resource without multitenancy; no hand test yet " <>
               "(report-what-the-kit-could-not-check)"}
        ) ++
        for(
          {resource, action} <- [
            {Lagrange.Hosting.Environment, :destroy},
            {Lagrange.Hosting.Environment, :rederive_availability},
            {Lagrange.Hosting.Environment, :update},
            {Lagrange.Hosting.Project, :destroy},
            {Lagrange.Hosting.SandboxRecord, :destroy},
            {Lagrange.Hosting.SandboxRecord, :record_request}
          ],
          do:
            {{resource, action, :missing_row},
             "Ash authorizes the owner check against the stored row, so a missing row answers " <>
               ":forbidden where the kit expects :not_found for an isolation by check; no hand " <>
               "test yet (report-what-the-kit-could-not-check)"}
        ) ++
        [
          {{Lagrange.Hosting.Mail.Outcome, :record},
           "its project_ref must name a project, which the kit does not seed (no such project); " <>
             "mail/gate_test.exs and mail/hold_test.exs record outcomes for a seeded project"},
          {{Lagrange.Hosting.Mail.Outcome, :settle, :missing_row},
           "the owner check runs as the atomic update's filter, so a missing row answers " <>
             ":not_found (a stale record) where the kit expects :forbidden for an isolated " <>
             "resource without multitenancy; mail/hold_test.exs settles held mail"}
        ] ++
        for(
          action <- [:for_project, :held, :sent_between],
          do:
            {{Lagrange.Hosting.Mail.Outcome, action, :another_tenant},
             "the kit cannot seed an outcome (its project_ref must name a project), so the " <>
               "member's own read finds none and another tenant's empty read proves nothing; " <>
               "mail/hold_test.exs reads a seeded project's outcomes"}
        )
end
