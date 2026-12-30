# Backlog

Open work items and pending design decisions, kept here (rather than only in
Claude's per-machine memory) so they survive across computers. Last synced
2026-12-30.

---

## Open backlog items

### Miscellaneous open items

- **#708 `mix credo --strict` findings.** 201 left (2026-12-30), #708a
  and #708b are done:
  - **#708c** `AliasOrder` (114 in 87 files)
  - **#708d** `AliasUsage` (87 in 28 files)
- **#823 Unescaped web addresses in the admin data browser.**
  `PanWeb.Admin.ShowPresenter.present/2` puts a string starting with http(s)
  into a link via `raw/1` without escaping it, so an address from a feed can
  inject HTML into the admin page (the CSP blocks inline scripts). Marked as
  known in `.sobelow-skips`.
