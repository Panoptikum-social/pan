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

- **#776 Feed check: enclosure probe doesn't follow redirects** (2026-12-19):
  `FeedProbe.head/1` (`lib/pan/feed_probe.ex`) calls `Download.head(url)`
  without `follow_redirect: true`, so an enclosure behind a 302 (tracking
  prefix, CDN) shows as "not reachable" with "the media file answers with
  HTTP 302". Seen on podcast 3872, all 10 enclosures. `Download.head/2`
  already follows redirects by hand as HEAD with `follow_redirect: true`.
  Since 73a7a01c (2026-10-18), not caused by the hackney update.

- **#708 `mix credo --strict` findings.** 2 refactoring opportunities, 153
  code readability issues, 51 software design suggestions (2026-11-20);
  plain `mix credo` is clean on the files touched by #705. To be tackled
  separately.
