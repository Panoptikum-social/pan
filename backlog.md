# Backlog

Open work items and pending design decisions, kept here (rather than only in
Claude's per-machine memory) so they survive across computers. Last synced
2026-11-05.

---

## Open backlog items

### Miscellaneous open items

- **#768 Check the API documentation against the code** (2026-12-19): the
  docs were checked for correctness before, but the API documentation
  (`pages/api.md` in the qed site `/daten/DATA/rust/sites/blog.panoptikum.social`)
  needs a check of its own. A bigger topic. Finding that triggered it:
  - **#767** `POST /jsonapi/users` requires `bot_check` with the string `"42"`,
    and the docs don't mention it. The API controller
    (`lib/pan_web/api/controllers/user_controller.ex`, `create/3`) uses the
    shared `User.registration_changeset/2`; the "42" question went into that
    changeset on 2019-05-21 (`dcd3d5b8` "too many spam bot accounts
    created..."), so API sign-ups without it have failed with 422 since then.
    A JSON integer `42` fails too (the check compares with the string `"42"`).
    `bot_check` stays in the API; it goes into the documentation.

- **#708 `mix credo --strict` findings.** 2 refactoring opportunities, 153
  code readability issues, 51 software design suggestions (2026-11-20);
  plain `mix credo` is clean on the files touched by #705. To be tackled
  separately.

### Later dependency updates (waiting for an upstream fix)

- **#715 idna CVE: EEF-CVE-2026-117678 (MEDIUM)** in idna 7.1.0: punycode
  labels are decoded before the 63-octet length check, so a long `xn--`
  label costs super-linear CPU. Fixed only in idna 8.0.0 (2026-11-12).
  Blocked by hackney 4.10.2 (`idna ~> 7.1.0`); hackney 4.12.x requires
  `idna ~> 8.0.0`, along with certifi 2.19, quic 3.x, webtransport 0.5.12
  and a newer h2. Deferred 2026-11-20 because hackney 4.12.2 was only one
  day old. When doing it: check that hackney 4.12 still reads
  `default_protocols` from the app env ([hackney-http2-disabled](docs/claude/hackney-http2-disabled.md)),
  run the tests, probe a few real feeds sequentially (incl. the 4 MB feed
  of podcast 3872), then `mix hex.audit` and `npm audit`.
