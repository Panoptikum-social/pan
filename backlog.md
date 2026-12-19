# Backlog

Open work items and pending design decisions, kept here (rather than only in
Claude's per-machine memory) so they survive across computers. Last synced
2026-11-05.

---

## Open backlog items

### Miscellaneous open items

- **#754 The sign-up bot filter from akrasia** (from akrasia #31, 2026-12-04):
  add akrasia's bot filter to pan's sign-up form. The user decided this for
  pan: "later the same for pan". Decided 2026-12-19: pan's "42" question stays
  (#764), the honeypot and the minimum fill-in time come on top, in the
  sign-up form (`lib/pan_web/live/user/new.ex`) only; the API sign-up stays
  unchanged (#765); no rate limit in the app, nginx does rate limiting (#766).
  The model to copy is
  the sibling repo `../akrasia`, `lib/akrasia_web/live/user_live/registration.ex`,
  with tests in `test/akrasia_web/live/user_live/registration_test.exs`. It works
  like this:
  - Honeypot: a text field `name="website"` sits outside the `user[...]` params,
    in a `<div class="hidden" aria-hidden="true">` with `tabindex="-1"` and
    `autocomplete="off"`. People don't see it; bots tend to fill it in.
  - Minimum fill-in time: `mount` stores `System.monotonic_time(:millisecond)`.
    A submit that comes sooner than `config :akrasia, :signup_min_seconds`
    (default 3) counts as a bot. `config/test.exs` sets it to 0; the bot-filter
    tests set it explicitly.
  - A suspected bot gets exactly the same answer as a person: the same flash,
    the same redirect. It gets no account and no mail, so it learns nothing.
  - In akrasia the check runs before a per-IP rate limit on sign-up mails
    (`Akrasia.RateLimit`, Hammer, #33); pan doesn't take that over (#766).
  Pan's sign-up form and flow differ from akrasia's (akrasia uses magic links,
  phx.gen.auth 1.8). Before building: state the files and the change, wait
  for the user's "go".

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
