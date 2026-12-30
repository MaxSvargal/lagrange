## ADDED Requirements

### Requirement: `coding-loop/FR-2184` - the loop's weights, limit families and effort checks come from the model table

The default weights of `coding-loop/FR-453` SHALL be `Lagrange.Models.shares/0`, the reference family's prices as shares of its input price, over five classes: `input`, `cache_creation` (five-minute writes), `cache_creation_1h`, `cache_read` and `output`. A call whose writes the stream does not split by TTL SHALL weigh them as five-minute writes. `loop: [budget: [weights:]]` SHALL keep overriding any class, and SHALL accept the four keys it accepts today. The `session_spend` and `change_spend` defaults SHALL be rescaled by the ratio of new to old weighted tokens over the recorded week of coder calls named in design.md, Evidence, so that week's calls total the same multiple of each wall within 2%.

`Lagrange.Loop.Agent.Stream` SHALL classify a refusal by its rate-limit type through `Lagrange.Models.limit_family/1`: a type naming a known family SHALL give that family, `seven_day` SHALL give a whole-account weekly hold, and a type the table does not know, or a refusal read from text alone, SHALL be classified as it is today. Loop config load SHALL refuse a model entry whose `effort` the model's row does not accept, naming the role and the accepted efforts, and SHALL log a warning, not refuse, for a model the table does not know.

#### Scenario: default weights are the reference shares {#coding-loop/FR-2184/S1}
- **GIVEN** the shipped table with opus at input 4, output 20, cache read 0.20, five-minute write 5 and one-hour write 8
- **WHEN** `Lagrange.Loop.Weights.defaults/0` is read
- **THEN** it returns input 1.0, cache_creation 1.25, cache_creation_1h 2.0, cache_read 0.05 and output 5.0

#### Scenario: the walls fall at the same point for the recorded week {#coding-loop/FR-2184/S2}
- **GIVEN** the recorded week's class totals of design.md, Evidence
- **WHEN** they are weighed with the old weights against the old `session_spend`, and with the new weights against the new one
- **THEN** the two multiples of the wall differ by at most 2%

#### Scenario: a family's weekly refusal names its family {#coding-loop/FR-2184/S3}
- **GIVEN** a rejection event with rate-limit type `seven_day_sonnet`
- **WHEN** the stream classifies it
- **THEN** it is a weekly refusal for family `sonnet`, and `seven_day` alone gives a whole-account weekly refusal

#### Scenario: an effort the model lacks is refused at load {#coding-loop/FR-2184/S4}
- **GIVEN** `loop: [models: [mechanical: [model: "haiku", effort: "xhigh"]]]` and a haiku row without `xhigh`
- **WHEN** the configuration loads
- **THEN** it raises naming `mechanical` and the efforts haiku accepts, and a `model: "claude-opus-9"` entry loads with a warning
