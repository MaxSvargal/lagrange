# An example steward policy (coding-loop/FR-365): the owner's standing
# grants as data. The host's real file is /etc/lagrange/steward.exs (or
# the path of `mix lagrange.loop steward --policy PATH`); this one is an
# example and is not read there.
#
# The file is read as literals and never evaluated: lists, keyword lists,
# strings, numbers and atoms only. An entry allows one action for one
# repository on the stream rows its `trigger` matches. The fixed deny list
# (product behaviour, money, stock, tenants, security, production rows,
# guard paths, the steward's own work) holds whatever an entry allows.
[
  caps: [turns_per_day: 40, tokens_per_day: 4_000_000, action_timeout_seconds: 1800],
  allow: [
    # Land a batch whose precommit is green; the host's check proves main after it.
    [
      id: "land-lagrange",
      action: :land,
      repo: "lagrange",
      trigger: [row: "verdict", gate: "precommit", status: "green"]
    ],
    # Rerun a step the reactor classified as flaky or lost.
    [id: "rerun-lagrange", action: :rerun, repo: "lagrange", trigger: [row: "classified"]],
    # Deploy the main the host's check proved green to staging; production is never a steward target.
    [
      id: "stage-lagrange",
      action: :deploy,
      repo: "lagrange",
      trigger: [row: "verdict", gate: "prepush", status: "green"]
    ],
    # Converge the loop host when only its own role changes.
    [
      id: "converge-loop-host",
      action: :converge,
      repo: "lagrange",
      trigger: [row: "verdict", gate: "converge"],
      limits: [roles: ["loop_host"]]
    ],
    # Answer an orchestrator ask with one of the listed options.
    [
      id: "answer-overflow",
      action: :answer,
      repo: "lagrange",
      trigger: [row: "ask", addressee: "orchestrator"],
      limits: [options: ["continue", "split", "rewrite"]]
    ],
    # coding-loop/FR-1653: answer a base conflict with the merge to make.
    [
      id: "answer-base-conflict",
      action: :answer,
      repo: "lagrange",
      trigger: [row: "ask", addressee: "orchestrator"],
      limits: [rule: "base_conflict"]
    ],
    # coding-loop/FR-2262: close a run_ended or orphaned item a later loop or a landing carries.
    [
      id: "close-run-ended",
      action: :close,
      repo: "lagrange",
      trigger: [row: "item", kind: "run_ended"],
      limits: [rule: "run_ended"]
    ],
    [
      id: "close-orphaned",
      action: :close,
      repo: "lagrange",
      trigger: [row: "item", kind: "orphaned"],
      limits: [rule: "orphaned"]
    ]
    # coding-loop/FR-594: approve a process draft that passes the fixed rule;
    # any other draft goes to the orchestrator with the test that failed.
    # Add it on a host only after a shadow pass over its open drafts:
    #
    # [
    #   id: "approve-tooling",
    #   action: :approve,
    #   repo: "lagrange",
    #   trigger: [row: "draft"],
    #   limits: [duplicate_ratio: 0.6]
    # ]
  ],
  # verification/FR-9126: once a day archive the finished changes of these
  # repositories and list the ones that stay open with their reasons.
  backlog: ["lagrange"],
  # coding-loop/FR-369: the sessions that are the orchestrator, whose turns
  # a host event started are wakes, and the floors the weekly metrics item
  # stops at. Set the first floors from a measured week (task 5.3).
  wakes: [orchestrator: ["lagrange-orchestrator"]]
]
