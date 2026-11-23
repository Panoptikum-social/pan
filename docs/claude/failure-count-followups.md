Failing-podcast series #35–#52 is closed (deployed 2026-10-02; key commits 57728daf retire at `>= 10`, 92b60d6d redirect persistence fix, 7c0567c5 restore of 220 overwritten feed URLs, d2687687 307 handling). Podbean pbcdn1 URLs rewritten to feed.podbean.com.

Decisions worth keeping:
- Retirement: `Pan.Updater.Podcast` retires when the new failure_count is `>= 10` (nil-safe); test in test/pan/updater/retirement_test.exs.
- Maintenance stats "retirement candidates" counts `failure_count >= 9` and not retired (0b4f60ee, 2026-10-10); prod showed 36 candidates afterwards, which the user is happy with.
- User-Agent blocks (qurancentral, muslimcentral etc.): no workaround, never spoof a browser UA; they just retire.
- Unchanged feed ("nothing to do") resets failure_count like a successful import.

Candidates jump (#725–#729, checked 2026-11-23 on dev, backup of 2026-11-22): 600 candidates (vs 36 on 2026-10-10), 380 hosts, clusters rss.dw.com 64, feedburner 45, 29content16.com 43 (DNS gone), anchor.fm 18; 595 added before 2020, most last episode 2007–2018; errors "not an rss feed", "Domain not resolveable", 404. A wave: 463 at 7, 682 at 8, 567 at 9 failures, nearly all at the 168 h interval (one failure per week, plus the monthly metadata refresh), so ~1,700 feeds started failing around late Sept / early Oct, then ~50–100 new per week. Expected to drop once they reach 10 and retire. The user's reading: old sites shut down (e.g. after a PHP security problem) rather than maintained; accepted, no spot checks wanted. The onset coincides with the HTTPoison 3 / hackney 4.8 upgrade (2026-10-01), not ruled out by data. Back-calculate onset as last_error_occured minus (failure_count − 1) × update_intervall.

Related open item: duplicate-title metadata refresh, see [podcast-title-clash](podcast-title-clash.md) (now in backlog.md).

**Why:** user confirmed on 2026-10-10 that retirement works as intended.

**How to apply:** treat retirement as settled; don't reopen unless the user brings it up.
