## ADDED Requirements

### Requirement: `coding-loop/FR-1610` - the build-lock wait line holds the holder's pid and command name and no argument

A loop command that waits on the build lock SHALL print `waiting for the build lock of KEY, held by process PID (COMM)`, where COMM is the executable's name read without its arguments. No argument of the holder SHALL appear in the line, a log or an event. This narrows the holder report of `coding-loop/FR-509` from the command line to the command name.

#### Scenario: the line holds no argv {#coding-loop/FR-1610/S1}
- **GIVEN** a live process that holds the build lock and was started with an argument `MARKER-ARGV`
- **WHEN** a loop command waits on that lock
- **THEN** the printed line holds the holder's pid and command name and does not hold `MARKER-ARGV`

#### Scenario: the wait still reports and ends {#coding-loop/FR-1610/S2}
- **GIVEN** the same holder, released after the first line
- **WHEN** the command waits
- **THEN** it prints the line within 10 seconds and runs once the holder is gone
