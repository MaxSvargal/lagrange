## ADDED Requirements

### Requirement: `coding-loop/FR-939` - a claim is read with `ls-remote` and `cat-file`, never fetched into a local ref

Code under `packages/lagrange_loop/lib` and `packages/gatehouse_openspec/lib`,
the skills under `packages/gatehouse_openspec/priv/claude_plugin/skills` and the
docs under `docs/agents/` SHALL NOT run or advise a `git fetch` with a
refspec whose source is `refs/claims/` or `refs/ids/` and whose destination is
a ref. They SHALL read a claim with `git ls-remote REMOTE refs/claims/CHANGE`
and `git cat-file -p SHA`, fetching the blob with `git fetch REMOTE SHA` when
it is not local, which stores no ref. A line of docs that states the rule
SHALL end with `(check: <gate step>)`.

#### Scenario: code that fetches a claim into a ref {#coding-loop/FR-939/S1}
- **GIVEN** a source file under `packages/lagrange_loop/lib` that runs `git fetch origin +refs/claims/*:refs/remotes/claims/*`
- **WHEN** the source rule runs
- **THEN** it fails naming the file, the line and the refspec

#### Scenario: reading a claim stores no ref {#coding-loop/FR-939/S2}
- **GIVEN** a mirror holding `refs/claims/C` and a clone that lacks the blob
- **WHEN** `Lagrange.Loop.Claims.read/1` and `IdClaims.info/4` run
- **THEN** both return the holder, and `git for-each-ref` of the clone lists the same refs as before

#### Scenario: a skill advises the fetch {#coding-loop/FR-939/S3}
- **GIVEN** a skill file that tells the reader to fetch `refs/claims/*` into `refs/remotes/claims`
- **WHEN** the source rule runs
- **THEN** it fails naming the skill file and the line
