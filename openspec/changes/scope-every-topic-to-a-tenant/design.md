## Decisions

- **D1. The tenant is the first segment after the prefix.** `run:<tenant>:<run>`,
  `images:<tenant>:<project>`, `host_requests:<tenant>:<project>`.
  `Events.topic/2` takes the tenant and the run's id; `subscribe/1` takes the
  run as today. `Hosting.host_requests_topic/2` names the host requests'.
- **D2. `Events.join/2` refuses.** It takes the tenant and a topic and
  answers `{:error, :not_this_tenants}` unless a segment of the topic is that
  tenant's id. The admin's experiments page subscribes through
  `Experiments.subscribe/0`, which is the operators' topic.
- **D3. The check reads declarations.** A publication names the tenant when
  one of its topic parts is the resource's tenant attribute (`tenant_id`, or
  the key of `tenant_content`). A resource with `isolated?(false)` is not
  held to it. A `topic` or `*_topic` function names one when an argument is
  `tenant_id`, `tenant`, `scope` or `run`, or a struct of one. Other findings
  stay in `ops/baselines/pubsub_topics.tsv` with a reason, shrink only.
- **D4. An event's own tenant is the topic's tenant.** A run event whose
  tenant is nil (an old row) is published on its run's tenant, read from the
  run.

### Enforcement

`mix pubsub.check`, in `mix precommit`.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Lagrange.Resource.PubSub.Check` | extended: the audit's reuse record names it |
| `Hosting.topic/1`, `Tenancy.topic/1`, `Billing.topic/1` | the pattern: the tenant first |
| A token in the topic | rejected: a topic is not a secret, and a token adds a thing to rotate |

## Risks / Trade-offs

- A product that spells an old topic joins nothing. The CHANGELOG names the
  three, and the live view loses a refresh rather than leaking an event.
