## ADDED Requirements

### Requirement: `coding-loop/FR-12298` - a platform check starts no heavy step while a product run waits

While a product's run is queued on a check host, a full check of the
platform (its prepush or `mix check`) on that host SHALL start no new heavy
step, SHALL say which run it waits for, and SHALL go on once no product run
is queued. A heavy step already running SHALL end normally. The aged-run
rule (`testing/FR-1408`) SHALL still bound the platform's wait.

#### Scenario: a platform step waits for a queued product run {#coding-loop/FR-12298/S1}
- **GIVEN** a platform prepush between two heavy steps and a product run in the queue
- **WHEN** the prepush asks for its next heavy step
- **THEN** the product run starts first, and the prepush names the run it waits for

#### Scenario: a running step is not stopped {#coding-loop/FR-12298/S2}
- **GIVEN** a platform prepush inside a heavy step
- **WHEN** a product run joins the queue
- **THEN** the step runs to its end
