# Backlog

Open work items and pending design decisions, kept here (rather than only in
Claude's per-machine memory) so they survive across computers. Last synced
2026-11-05.

---

## Open backlog items

### Miscellaneous open items

- **#822 Forms with `phx-change` but without an `id`** (2026-12-30): LiveView
  can't restore their input after a reconnect and warns about it in the
  tests. `live/admin/translations.ex:65` (seen in the test run) and
  `live/moderation/moderate.ex:240` (found by searching).

- **#708 `mix credo --strict` findings.** 2 refactoring opportunities, 153
  code readability issues, 51 software design suggestions (2026-11-20);
  plain `mix credo` is clean on the files touched by #705. To be tackled
  separately.
