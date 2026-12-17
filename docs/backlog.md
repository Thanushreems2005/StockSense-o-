# Stage 1 Backlog

Date: 2026-12-17

## Must do before any real data is loaded

- [ ] Recipe hash: Unicode NFC normalisation (unicodedata.normalize) and drop empty or whitespace-only strings at every level, tests first; changing hashes later needs a hash_version bump
- [ ] skus: decide CHECK colour = lower(btrim(colour)) and the size case rule

## Later (before the engine, or when touched)

- [ ] L-12: default field name should be treatment; fail loudly when the field is absent
- [ ] L-17: add an ordered_attributes parameter so ordered-list recipes verify
- [ ] L-21: allow open-ended ranges where valid (status events, memberships); seasons keep end required
- [ ] L-15/L-16 ignore taxonomy_version (low priority)
- [ ] Key types: INTEGER vs BIGINT consistency (decide and log)
- [ ] Status primary key is store_status_history_id in the database; sync the docs that say status_id
- [ ] Sync the column register and constraint inventory with the database (source and reported_by NOT NULL, no defaults)
- [ ] Explicit ON DELETE rules for foreign keys (currently default NO ACTION)
- [ ] Open design decisions: PARTIAL event with no affected_share (flag only?), FULL event with share below 1, who may mark an event verified
- [ ] Constraint-name assertions for batch_01, batch_03, batch_04, batch_05
- [ ] T-32 is an empty placeholder (C-40 untested)
- [ ] Numeric sentinel values (-1, 9999) handled at sales ingest (step 5)
- [ ] Break-it script: for each constraint, copy the database, drop it, confirm its test fails
- [ ] Regenerate the ERD; put the review documents in docs/
