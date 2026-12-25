---
name: apply
description: Surface the top 3 TPM roles worth applying to today. Refreshes the opportunities backlog, sweeps your inbox for status updates, finds fresh ATS-native listings, scores them against your fitment rubric, and returns only true fitment-5/4 matches with the story to lead with. Use when you say "/apply", "what should I apply to today", or "top 3 jobs today".
---

# Top 3 jobs to apply today

Goal: hand the user **three (or fewer) TPM roles genuinely worth their morning** —
verified open, product-company, matched to their actual story. **Never pad the
list.** Fewer good options is better than three mediocre ones.

This skill orchestrates the discovery engine (the `apply-pipeline` Python scripts
in `Job-applications-TPM/`) plus the tracker/folder bookkeeping around it. It
reads and writes the user's own files — nothing is hardcoded to one person.

> **Setup note:** this skill assumes the discovery engine and trackers are in
> place (see the repo README). Steps that need optional connectors — the Gmail
> inbox sweep (Step 1b) and the summary draft (Step 9) — are marked
> **[needs Gmail]**; the referral lookup (Step 6b) is marked **[needs browser]**.
> When a connector isn't available, skip that step, say so, and continue.

---

## Hard rules for Bash calls

- **Don't `cd "<path>" && …`** — the working directory is already the project
  root. Use relative paths: `bash Job-applications-TPM/run_discovery.sh`.
- **Don't inline `python3 -c "<multi-line>"`** — extend or call a real `.py`/`.sh`
  helper instead.
- Keep redirects (`>`, `2>`) inside wrapper scripts, not on the outer command.
- **Never write either tracker workbook without the lock.** The pipeline scripts
  already take it. For any other edit, use `edit_workbook()` from `tracker_io.py`,
  so an overlapping run can't silently overwrite the change.

---

## Step 1 — Load state

Load in parallel; skim, don't dump (you only need company + title + status):

1. **Resume:** newest `*Resume*.pdf` in `me/` (don't hardcode the filename).
2. **Goals:** `me/goals.md`.
3. **Applications:** `Job-applications-TPM/Application tracker.xlsx` — every row.
   Roles marked `Applied - awaiting response` are excluded from new suggestions.
4. **Priorities:** `Job-applications-TPM/priorities.md`.
5. **Opportunities backlog:** `Job-applications-TPM/TPM opportunities.xlsx`.
6. **Rejected:** `Rejected/` folder names (don't re-suggest an exact rejected role).
7. **Learned preferences:** `Job-applications-TPM/rejection-learnings.md`, if it
   exists (used in Step 4).

## Step 1a — Promote completed Pending-applications folders

Run the promotion script (from the apply-pipeline engine; needs `openpyxl`):

```bash
python3 Job-applications-TPM/promote_pending.py
```

For each folder in `Pending-applications/` that now contains a file with `Resume`
in the name, it moves the folder up to `Job-applications-TPM/<Company>/` (merging
if that company folder already exists), writes an `Application tracker.xlsx` row
(`Date applied` = today, `Status` = `Applied - awaiting response`, carrying
`Title`/`Link` from the matching opportunities row — updating an existing row
rather than duplicating), and flags the opportunities row `Applied = Y`. Folders
without a resume are left in place. It prints which folders it promoted or
skipped — surface that in the Step 8 log.

## Step 1b — Email sweep **[needs Gmail]**

Fold the whole "job application status" check into `/apply` so the tracker is
fresh before dedup. **If no Gmail connector is available, skip this step and note
it.**

1. Read the last-checked timestamp from `Job-applications-TPM/.last-status-check`
   (plain ISO timestamp) as `T_prev`. If missing, default to the earliest
   `Date applied` in the tracker. Capture the current time as `T_scan_start`.
2. Search Gmail in the window `T_prev → T_scan_start` for messages about any
   company in `Application tracker.xlsx`. Cover: auto-confirmations,
   auto-rejections, recruiter outreach, OA/interview invites, scheduling, offers,
   post-interview rejections. Search **per active company name**, scoped to the
   window; triage on subject/sender metadata first, open the body only when a
   stage change hinges on it. Scan the whole window, with no cap on threads. If it
   is longer than 72 hours (stale or missing cursor), sweep oldest-first, advance
   the cursor as you go, and say so in the Step 8 log.
3. Update the tracker:
   - **Auto-confirmation** → no status change (note only).
   - **Auto-rejection** → `Status = Auto rejection`; move
     `Job-applications-TPM/<Company>/` → `Rejected/<Company>/`.
   - **Recruiter / OA / interview / offer** → `Status` reflects the stage; folder
     stays put.
   - **Post-interview rejection** → `Status = Rejected`; move folder to `Rejected/`.
4. **Save the tracker and finish every folder move FIRST. Only then** write
   `T_scan_start` to `.last-status-check`, not the current time, or mail that
   arrived during the sweep is skipped. (Order is load-bearing: the cursor
   declares "everything up to here is processed" — advancing it before the writes
   commit means a crash silently drops those emails forever. Worst case of doing
   it last is a harmless re-scan.)
5. Capture a short summary (folders moved, statuses changed, anything needing the
   user's input) for Steps 8–9.

Re-read `Application tracker.xlsx` after 1a + 1b before continuing.

## Step 2 — Re-verify the opportunities backlog

Run the purge script (from the apply-pipeline engine; needs `openpyxl`):

```bash
python3 Job-applications-TPM/purge_opportunities.py
```

It sweeps `TPM opportunities.xlsx`: moves rows where `Worth Applying = N` OR
`Valid? = N` to the append-only `Rejected opportunities` sheet (with today's date
and a one-line reason), deletes rows where `Applied = Y`, and renumbers `S.No`.
Rows where `Applied` is blank/`N` are left alone. The `Rejected opportunities`
sheet is never re-surfaced.

The user's own `Reason for not applying` note moves with the row. It is separate
from the automatic `Reason` column (which gate fired). Never overwrite one with
the other: the user's words are what `/rejection-learnings` learns from.

**One thing the script doesn't do:** if a deleted `Applied = Y` row isn't yet in
`Application tracker.xlsx`, append a tracker row for it (the user may have marked
`Applied` directly without going through `Pending-applications/`). Check after the
purge and add any missing rows.

## Step 3 — Discover fresh roles (ATS JSON APIs)

Discovery is JSON-API driven, not search-snippet driven — going straight to each
ATS's public JSON endpoint avoids the stale-snippet problem entirely.

**Run the engine. Do not reconstruct the command:**

```bash
bash Job-applications-TPM/run_discovery.sh
```

The wrapper runs `discover.py` with the backlog and `seen.json` as dedup sources
and writes `Job-applications-TPM/apply_candidates.json`. It loads
`ats-targets.yaml`, fetches each verified company's public JSON endpoint in
parallel (Greenhouse, Lever, Ashby, SmartRecruiters, Workday, HiBob, Rippling,
Oracle, Amazon, Apple, Netflix), and filters every role through:

- **Title filter** (`title_filter.py`) — Senior+ TPM + qualified Program/Project
  Manager (Engineering); excludes EPM, coordinator, AI-titled, non-eng domains.
- **Location + salary filter** (`config.py`) — your geographic rules and comp
  floor. **# EDIT `config.py` for your own location/salary targets.**
- **Freshness** — postings updated within the last N days (`DEFAULT_MAX_AGE_DAYS`).
- **Dedup** — against both sheets of `TPM opportunities.xlsx` and `seen.json`. The
  tracker and `<Company>/` folders are checked in Step 5.

Returns a ranked JSON candidate list with embedded JD text, salary if available,
and dedup notes. **Don't layer extra WebSearch on top of this for verified
companies** — the JSON path is the source of truth. Snippets are not verification.

Check `companies_failed` in the output's `stats`. A few failures are normal, and
Workday boards are often rate-limited. If many failed, say so in Step 8: those
companies were not searched.

## Step 3a — LinkedIn fallback for companies with no clean JSON

Companies marked `status: todo` in `ats-targets.yaml` (Workday-hardened, custom
ATSes) have no clean public JSON. Cover them with the fallback:

```bash
python3 Job-applications-TPM/linkedin_fallback.py --out Job-applications-TPM/linkedin_candidates.json
```

It fans out over several keyword × city × time-window LinkedIn guest searches
(each returns only ~60 cards and can't be paged), applies the same
`title_filter.py` rules, and enriches the top survivors. **It takes several
minutes**, so run it in the background. Candidates carry `source:
linkedin_fallback` and feed the same dedup pipeline. They're verified only by
being a live posting within the freshness window — flag them
`⚠ Verify still open before applying`.

**Read the `RESULT=` line; don't assume `ok`:**
- `degraded`: some queries were throttled, so coverage is partial. Log it.
- `no_jd=N`: N roles have no JD text (`needs_jd_review`). Don't infer their scope
  or salary.

## Step 4 — Score against the fitment rubric

For every verified-open candidate, apply this rubric. Score is the result, not
vibes. **# EDIT every bracketed target below to match your own search.**

**Apply the learned preferences first.** Each entry under "Approved learnings" in
`rejection-learnings.md` is a **soft anti-signal**: deprioritize a match, and if it
still surfaces, attach the entry's `⚠` surface-flag so the user sees why and can
override. Never turn a learning into a hard drop or a zero score. Ignore entries
under "Proposed". No file, or nothing approved? Score normally.

### Must-haves (gate — no Fitment ≥3 without ALL of these)

1. **The role is TPM work — judged by JD scope, not the title string.**
   Auto-pass on "Technical Program Manager" / "Technical Project Manager" (any
   seniority below Principal). Adjacent titles ("Senior Program Manager
   (Technical)," "Delivery Lead (Engineering)") pass **only if** the JD shows all
   three: cross-functional execution across eng teams; ownership of technical
   roadmap / dependency management; a technical-fluency bar (architecture, APIs,
   distributed systems, cloud). Hard-excluded regardless of JD: Engineering
   Program Manager (EPM), coordinator-level seats, external-client services
   delivery.
2. **Employer builds or runs software/hardware as a core part of the business.**
   Product companies are the center of the target (`# EDIT`: large in-house
   engineering orgs, such as banks, can count too). The real test is must-have #1:
   a product/platform engineering seat passes, an IT-change or reporting seat
   fails. Never consulting, audit, staffing, or an agency post that won't name the
   employer.
3. **Location** — `# EDIT: your acceptable locations / remote rules`. Keep it in
   step with `config.py`. If a location passes only above a salary floor and no
   salary is listed, let it through with `⚠ Salary not listed — verify before
   applying`.
4. **Posting verified open in the freshness window via ATS-native URL** — no
   aggregator-only sources.

### Strong-positive signals (each pushes Fitment 4→5)

5. **Domain overlap with the resume** — `# EDIT: your domains`.
6. **Scope signal** — "X engineering teams," "drive roadmap across," named
   workstream counts. Specific numbers beat generic "coordinate."
7. **Tech-fluency expectation** — JD names distributed systems / APIs / cloud /
   system-design rounds.
8. **Salary at or above your floor** (`# EDIT`).
9. **Culture/stress signal** — async-first, public eng blog, transparent comp,
   a leadership-principles framework.
10. **Target-list company** (from `priorities.md`).

### Anti-signals (hard veto — drop to Fitment ≤2)

- **AI-centered role** — title contains AI/ML/GenAI/LLM/Agentic, OR the JD's
  primary requirement is AI/ML domain expertise. (`# EDIT/REMOVE if AI roles are
  in-scope for you.`) Soft case still OK: a company that *touches* AI where the
  TPM scope is broader.
- JD is status-meeting / portfolio-reporting work with no engineering-team
  ownership.
- Employer is consulting / audit / staffing.
- Onsite-only in a city requiring relocation you won't do.

### Rubric

| Score | Rule |
|---|---|
| **5** | All 4 must-haves + ≥5 strong-positives + 0 anti-signals + a domain bullseye |
| **4** | All 4 must-haves + ≥3 strong-positives + 0 anti-signals |
| **3** | All 4 must-haves + ≥1 strong-positive |
| **2** | Misses 1 must-have OR has 1 anti-signal |
| **1** | Misses 2+ must-haves OR multiple anti-signals |

**WebFetch budget:** cap JD page fetches (~8/run). Spend them on candidates that
would be top-3 picks or sit on a 3-vs-4 boundary. "Missing metadata" is never on
its own a reason to fetch — note `salary unlisted` and move on. If the budget runs
out, say how many roles were scored on metadata alone.

## Step 5 — Pick the top 3 (or fewer)

- Eligible pool = **Fitment 5 and 4 only**. Never surface a 3 in the daily top 3.
- Rank by Fitment, then by your location preference, then by posting freshness.
- **If fewer than 3 qualify, say so honestly.** Show the 1 or 2 you have and state
  you didn't pad. Never surface 3s to fill space.
- **Run the layered dedup** (from the apply-pipeline engine; needs `openpyxl`)
  against the trackers and on-disk folders:

  ```bash
  python3 Job-applications-TPM/dedup_check.py --candidates Job-applications-TPM/apply_candidates.json --candidates Job-applications-TPM/linkedin_candidates.json --pretty
  ```

  (Drop the second `--candidates` if Step 3a didn't run.) It reads `Application tracker.xlsx`, the `Rejected opportunities` sheet, and the
  `<Company>/` folders, and returns a verdict per candidate:
  - `exact_match` (any `match_source`) → **drop silently**; log the drop +
    `match_source` for audit.
  - `company_match` → surface with `⚠ already applied to <Company> — verify this
    is a different role`.
  - `fresh` → surface clean.

  Trust the verdict field — don't re-derive the drop rule by eye. `Rejected/`
  folders aren't read by the script; check those yourself and surface (don't
  silently drop) a same-company role so a genuine second role isn't lost.

## Step 6 — Warm-story hook

For each pick, name which of the user's flagship stories (from `TPM-Stories/`) is
the best STAR match for the cover letter / first recruiter call, and why it lands.
Read `TPM-Stories/_index.md` to match by tag. **Never invent a story** — if
nothing in the bank fits, say so.

## Step 6a — Readiness gap

For each pick, diff the JD against the resume into three short lines:
- **You clearly meet:** the 2–3 must-haves the resume already proves.
- **Gaps to address:** what the JD stresses that the resume doesn't cover.
- **Emphasize:** the 1–2 things to foreground, tied to the warm story.

Don't rewrite the resume here — that's a separate tailoring step.

## Step 6b — Who can refer **[needs browser]**

Only for picks the user has already committed to (row marked `Worth Applying = Y`)
and only if a browser connector is available. Search the user's own LinkedIn
1st-degree connections at each pick's company, read **only the people-search
result cards** (never open a profile, never solve a CAPTCHA, never enter
credentials), and write the best ask into a `Who can refer` column in
`TPM opportunities.xlsx`. If no browser is connected or LinkedIn walls, hand the
user the search link instead. Skip silently in the no-browser case.

## Step 7 — Output + tracker write

Output format:

```
## Top N to apply today (N = 1, 2, or 3)

### 1. <Company> — <Title> (<Location>, <Remote/Hybrid>)
**Fitment: 5/5** · **Apply:** <ATS URL> · **Salary:** <if known>
**Why it fits:** <must-haves cleared + strongest signals, one sentence>
**Warm story:** <which story to lead with, and why>
**You meet / Gaps / Emphasize:** <the three readiness lines>
**Who can refer:** <best ask, or "link handed", or "—">
<dedup flag if present>
```

Then one sentence on pipeline state: how many backlog rows are still live, how
many fresh ATS-verified roles you scanned, how many made the cut.

**Tracker write:** add new verified-open Fitment-4-or-5 roles to
`TPM opportunities.xlsx` (whether or not they made today's top 3 — they're future
candidates). Don't add Fitment ≤3. Use the script, one call per role:

```bash
python3 Job-applications-TPM/add_opportunity.py --company "<Company>" --title "<Title>" --location "<Location>" --remote "<Y/N/Hybrid>" --link "<URL>" --posted "<YYYY-MM-DD>" --fitment "<N — reason>" --salary "<range or Unknown>"
```

It skips roles already on either sheet, continues `S.No`, and swaps a LinkedIn link
for the company's own posting when it can find and load it. **Pass the URL as you
have it.** Never hand-build a posting URL, and don't "fix" one it left as LinkedIn:
that means the company has no public JSON or no confident match. Put any `⚠` flags
at the start of `--fitment`.

To check links already in the backlog (read-only):
`python3 Job-applications-TPM/resolve_ats_url.py --verify-links`.

## Step 7a — Promote committed rows into Pending-applications

Sweep `TPM opportunities.xlsx`. For every row where `Worth Applying = Y` AND
`Valid? = Y` AND `Applied` is blank:

- Create `Job-applications-TPM/Pending-applications/<Company>/` if absent (don't
  overwrite an existing folder).
- Inside it, create a JD document named `<Role title>.docx` (sanitize the
  filename). Source the JD from this run's candidate JSON (embedded text) if
  present; else WebFetch the `Link`; else write a placeholder .docx with role,
  company, location, link, salary, Fitment, and a note to paste the JD from the
  link.

## Step 7b — Log coverage gaps

Companies found only on LinkedIn are blind spots: next run they may not show up.
Queue them:

```bash
python3 Job-applications-TPM/log_coverage_gaps.py --candidates Job-applications-TPM/linkedin_candidates.json
```

Then clear any you rejected in Step 4 as a company type you'd never target
(`--remove "Company A" "Company B"`). Keep companies you'd consider but didn't pick
today. When unsure, keep it.

Work through the queue every week or so, highest `times_seen` first: find each
company's ATS, **fetch its JSON endpoint**, and add it to `ats-targets.yaml` as
`status: verified` only if jobs come back, else `status: todo`. Then `--remove` it.

## Step 8 — Daily log (optional)

If the user keeps `daily-notes/`, append a one-line summary under a
`## Daily applies` heading: `HH:MM — /apply: surfaced N roles (top picks: …).`
Use the user's local timezone (see `CLAUDE.md`). A bare `date` in a cloud session
is UTC, so set `TZ` explicitly.

List anything that failed or degraded under `## Errors & infra`, one line each: a
crash, throttled LinkedIn queries, many failed companies, an exhausted fetch
budget. A thin result caused by a failure must not read as a quiet day. Also list
the exact-match drops with their `match_source`, so a wrong drop can be traced.

## Step 9 — Draft a summary email **[needs Gmail]**

If a Gmail connector is available, create a **draft** (never send) to the user's
own address summarizing the picks + any pipeline updates from Steps 1a/1b/7a.
Skip if no Gmail connector.

---

## Failure modes to avoid

- **Don't trust search snippets.** Verify via the ATS-native URL.
- **Don't add EPM roles** even when adjacent.
- **Don't suggest consulting / professional-services firms** even if titled TPM.
- **Don't pad to 3.** One real Fitment-5 beats three fillers.
- **Don't re-suggest applied or rejected roles.**
- **Don't report a degraded run as a clean one.** Say what wasn't searched.
- **Never fabricate** a story, metric, or JD detail.
