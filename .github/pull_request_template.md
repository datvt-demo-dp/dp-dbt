## What changes

<!-- Which models, and what do they mean differently afterwards? -->

## Why

## Did the numbers move?

<!-- A model change that alters a mart's figures needs that saying out loud,
with a before and after. "Refactor" is not an answer if a row count changed. -->

- [ ] No mart's figures change
- [ ] Figures change, and the reason is below

## Checks

- [ ] `make check` passes (parse + lint)
- [ ] The slim build on this pull request is green
- [ ] Unit tests cover the behaviour this changes, not only that it runs
- [ ] If an SCD2 rule changed, a unit test fails on the old behaviour

## History and rebuilds

<!-- `raw_history` is rebuilt from the landing zone; `snapshots` cannot be
rebuilt from anything. A change that affects either needs this section. -->

- [ ] Nothing here changes how history is built
- [ ] It does, and an incremental run still produces what a full refresh would
- [ ] It touches a snapshot, whose history exists nowhere else
