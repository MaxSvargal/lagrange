## Why

A PubSub topic authorizes nothing, so its name is the whole boundary. A
run's topic is `run:<run id>` with no tenant
(`packages/lagrange_engine/lib/lagrange/engine/events.ex:24`), and
`Events.join/1` subscribes to any string a caller gives
(`packages/lagrange_engine/lib/lagrange/engine/events.ex:47-50`), its moduledoc noting that a bare uuid would receive
"any tenant's live events". Image batches (`images:<project id>`) and host
requests (`host_requests:<project>`) also name no tenant. `pubsub_check`
checks only where a subscription sits (`audit-the-architecture` S1, D2 and
finding 2).

## What Changes

- A run's topic names its tenant, as do image batches and host requests.
  A subscriber that holds the wrong tenant joins nothing.
- `Events.join/1` is gone from the public surface. `Events.join/2` takes the
  tenant and refuses a topic that does not name it; `RunFeed.follow_topic/3`
  passes the scope's tenant.
- `mix pubsub.check` also reports a topic that names no tenant: an
  `Ash.Notifier.PubSub` publication without the tenant, and a topic function
  (`topic` or `*_topic`) with no tenant in its arguments, outside a shrinking
  allowance with a reason.

## Decisions

- 2026-11-24, operator's brief: "draft, then implement" (Phase 1, item 2).
  The orchestrator applies that approval; it is not its own.
- 2026-11-24, orchestrator: a topic of a person (a session, a membership, a
  messenger link), of the platform's own staff or of the platform itself
  names no tenant; it is in the allowance with that reason. The stop of a
  run (`agents:run_stop:<run id>`) carries only the run's id and stays.
- 2026-11-24, orchestrator: no old topic is kept beside the new one. Two
  names for one event would keep the leak open for a release.

## Impact

- `packages/lagrange_engine/lib/lagrange/engine/events.ex`,
  `packages/lagrange_model_access/lib/lagrange/model_access/images/batch.ex`,
  `packages/lagrange_hosting/lib/lagrange/hosting/host_request.ex`,
  `packages/lagrange_web_kit/lib/lagrange_web/run_feed.ex`,
  `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/experiment_live/page.ex`,
  `packages/lagrange_resource/lib/lagrange/resource/pubsub/check.ex`.
- Axonn and Reelsberry: a call of `Events.topic/1` or `Images.topic/1`, and a
  subscription that spells `host_requests:<project>`, change with the pin.

## Non-Goals

- Authorizing a subscriber beyond the topic's name.
- Cross-node PubSub, and the run stop topic.

## Assumptions

- A tenant id in a topic is not secret: the topic's subscribers hold it.

## Consumers

- `packages/lagrange_web_kit/lib/lagrange_web/run_feed.ex`, whose `follow_topic/3` a product's live views use.
  Cost: a topic without the view's tenant joins nothing and logs a warning.
  Escape hatch: none; a product spells the tenant in its own publications.
- Axonn and Reelsberry, whose gates run `mix pubsub.check`.
  Cost: their resources' publications name the tenant, or a row in
  `ops/baselines/pubsub_topics.tsv` says why not.
  Escape hatch: that row.
