## ADDED Requirements

### Requirement: `web-shell/FR-1950` — a product declares each experiment and flag in code, and a bad declaration stops the boot

A product SHALL declare each experiment as a module naming a key, a
version, two or more variants with integer weights that sum to 10 000, a
control variant among them, and the goals it counts; a flag SHALL be the
same declaration with exactly the variants `off` and `on`, `off` as the
control, and a rollout share in place of weights. The boot SHALL stop,
naming the module and the fault, when two declarations share a key, a key
or variant is not a lowercase identifier, the weights do not sum to
10 000, or the control is not one of the variants.

#### Scenario: a valid A/B/C declaration boots {#web-shell/FR-1950/S1}
- **WHEN** a product declares an experiment with variants `a`, `b`, `c` weighted 3334, 3333, 3333 and control `a`
- **THEN** the product boots and the experiment is listed with its three variants

#### Scenario: each fault stops the boot with the module's name {#web-shell/FR-1950/S2}
- **WHEN** the boot meets, one at a time, a duplicated key, weights summing to 9 999, a control outside the variants, and a variant named `Big Blue`
- **THEN** each boot stops and its message names the declaring module and that fault

### Requirement: `web-shell/FR-1951` — a variant comes from the query, then the conclusion, then the cookie, then the bucket

For a declared key the platform SHALL give a browser request the variant
from the first of: a query parameter `ab_<key>` (experiments) or
`ff_<key>` with `on` or `off` (flags) naming a declared variant; the
deployment's conclusion for that key; the browser's stored assignment of
the same version; and the browser's weighted bucket. A query or conclusion
variant SHALL be marked forced, and a query variant SHALL be stored so
the next request without the parameter keeps it. A query value that
names no declared variant SHALL be ignored, never refused, and an empty
one SHALL clear a stored forced variant. A request whose
user agent is a known crawler SHALL get the control, forced, and no
cookie. Reading a variant without enrolling SHALL return the stored or
forced variant, or nothing, and SHALL store nothing.

#### Scenario: each source wins over the ones after it {#web-shell/FR-1951/S1}
- **WHEN** requests carry every combination of a query variant, a conclusion, a stored assignment and a bucket
- **THEN** each request gets the variant of the first source present in the order query, conclusion, stored, bucket, and only query and conclusion variants are marked forced

#### Scenario: a forced variant sticks until it is cleared {#web-shell/FR-1951/S2}
- **WHEN** a browser opens `/?ab_front=b`, then `/`, then `/?ab_front=`, then `/`
- **THEN** the first two requests get `b` marked forced, and the last gets the browser's bucket variant, not forced

#### Scenario: an unknown query variant is ignored {#web-shell/FR-1951/S3}
- **WHEN** a browser opens `/?ab_front=zzz` for an experiment with variants `a` and `b`
- **THEN** the page is served with the stored or bucket variant and no error

#### Scenario: a crawler sees the control and gets no cookie {#web-shell/FR-1951/S4}
- **WHEN** a request with a search engine crawler's user agent reads an experiment whose control is `a`
- **THEN** it gets `a`, the response sets no assignment cookie, and nothing is counted

#### Scenario: peeking enrols nobody {#web-shell/FR-1951/S5}
- **WHEN** a browser with no stored assignment peeks at an experiment, and then a browser stored on `b` peeks
- **THEN** the first gets nothing and its response stores no assignment, and the second gets `b`

### Requirement: `web-shell/FR-1952` — the bucket is a deterministic weighted function of the visitor, the key and the version

A browser's bucket variant SHALL be a pure function of its visitor id,
the experiment's key and its version, landing in each variant with that
variant's share of weight. A stored assignment of the current version
SHALL win over a bucket computed from changed weights, so a weight change
moves only browsers not yet enrolled; a stored assignment of an older
version SHALL be discarded and the browser bucketed again.

#### Scenario: the same visitor, key and version give the same variant {#web-shell/FR-1952/S1}
- **WHEN** the bucket is computed twice for any generated visitor id, key, version and weights
- **THEN** both results are the same variant

#### Scenario: shares follow the weights {#web-shell/FR-1952/S2}
- **WHEN** 100 000 random visitor ids are bucketed into weights 5000/5000, 9000/1000, and 3334/3333/3333
- **THEN** each variant's share is within 1 percentage point of its weight's share

#### Scenario: enrolled browsers keep their variant through a weight change; a new version reshuffles {#web-shell/FR-1952/S3}
- **WHEN** a browser enrolled in `a` returns after the weights change from 5000/5000 to 1000/9000, and again after the version is bumped
- **THEN** the first return keeps `a`, and the second gets the bucket of the new version

### Requirement: `web-shell/FR-1953` — assignments live in one signed first-party cookie, and a response that read one is not shared

The platform SHALL keep a browser's visitor id and assignments in one
signed cookie that is HttpOnly, SameSite=Lax, Secure when the request is
HTTPS, lives 180 days, and holds no personal data. A cookie whose
signature fails SHALL be replaced as if absent, never refused; entries for
undeclared keys or older versions SHALL be dropped when the cookie is
next written; the cookie SHALL be written only when its content changed.
A response whose request read an assignment SHALL carry
`cache-control: private` and `vary: cookie`.

#### Scenario: a first visit writes the cookie with the required attributes {#web-shell/FR-1953/S1}
- **WHEN** a browser with no cookie opens a page that enrols it, over HTTPS
- **THEN** the response sets one assignment cookie, HttpOnly, SameSite=Lax, Secure, max-age 180 days, whose decoded value holds only a random visitor id and the assignment

#### Scenario: a tampered cookie is replaced, not refused {#web-shell/FR-1953/S2}
- **WHEN** a browser sends the cookie with one byte changed
- **THEN** the page is served, and the response sets a new cookie with a new visitor id

#### Scenario: stale entries are dropped and an unchanged cookie is not rewritten {#web-shell/FR-1953/S3}
- **WHEN** a browser holding entries for an undeclared key and for an older version opens a page, and then opens it again
- **THEN** the first response writes a cookie without those entries, and the second writes no cookie

#### Scenario: a response that read an assignment is private and varies by cookie {#web-shell/FR-1953/S4}
- **WHEN** one page reads an assignment and another reads none
- **THEN** the first response carries `cache-control: private` and `vary: cookie`, and the second's headers are unchanged

### Requirement: `web-shell/FR-1954` — a flag is on for its rollout share, and the deployment can force it

A flag SHALL be on for a browser when its variant is `on`, its bucket
landing on `on` for the declared rollout share of browsers. The deployment
SHALL be able to conclude any experiment at one of its variants, or force
any flag on or off, through the `LAGRANGE_EXPERIMENTS` setting
(`key=variant` pairs separated by commas), without a code change; a pair
naming an undeclared key or variant SHALL be logged as a warning at boot
and ignored.

#### Scenario: a 20% rollout turns on for about a fifth of browsers {#web-shell/FR-1954/S1}
- **WHEN** 100 000 random visitor ids read a flag with a 20% rollout
- **THEN** between 19% and 21% of them read it on

#### Scenario: the setting concludes and forces {#web-shell/FR-1954/S2}
- **WHEN** the deployment sets `LAGRANGE_EXPERIMENTS=front=b,preview=on,ghost=x` and browsers bucketed anywhere read `front` and `preview`
- **THEN** every browser reads `front` as `b` and `preview` as on, both forced, and the boot logs one warning naming `ghost`
