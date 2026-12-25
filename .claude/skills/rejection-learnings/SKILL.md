---
name: rejection-learnings
description: Learn from the roles you turned down. Reads your own "Reason for not applying" notes, clusters them by theme, and proposes soft scoring rules so /apply stops resurfacing the kinds of role you keep declining. Proposes only; nothing goes live until you approve it. Use when you say "/rejection-learnings", "learn from my rejections", "why do I keep passing on these roles", or as a weekly scheduled run.
---

# Learn from the roles you declined

Goal: turn the reasons the user types when passing on a role into a short list of
**soft** scoring rules that `/apply` Step 4 reads. The user shouldn't have to
explain the same "no" twice.

This is about roles the *user* declined, not companies that rejected the user.

> **Propose, never apply.** These rules are subtractive. An over-broad one hides
> good roles, and nobody notices a role that never appeared. So every rule waits
> for an explicit yes, and even an approved rule only deprioritizes and flags. It
> never drops a role.

## Files

- **Input:** `Job-applications-TPM/TPM opportunities.xlsx`, column
  `Reason for not applying`.
- **Memory:** `Job-applications-TPM/rejection-learnings.md`. If it doesn't exist,
  create it from `rejection-learnings.template.md`.

## Step 1 — Read the user's reasons

Collect every non-blank `Reason for not applying` from:

- the `Rejected opportunities` sheet, and
- rows on `Opportunities` marked `Worth Applying = N` that haven't been purged yet.

Find columns by **header name**; the two sheets are laid out differently. Ignore
the `Reason` column, which is written by the purge script and only records which
gate fired. You want the user's own words.

If the column is missing or empty, say so, explain that a few words per declined
role is all this needs, and stop.

## Step 2 — Read what's already known

Read all of `rejection-learnings.md`. Skip any theme already listed under
**Approved**, **Proposed**, or **Declined**. That is what stops the same suggestion
coming back every week. New evidence for an approved theme: add it to that entry's
evidence line and move on.

## Step 3 — Cluster by theme

Group the remaining reasons by the *kind* of role, not the company. Then decide:

| Evidence | Action |
|---|---|
| 2+ reasons share a theme | Propose it |
| One reason, but categorical: it rules the role out however good the rest is ("requires a security clearance") | Propose it |
| One reason that is taste or circumstance ("salary a bit low") | Record as a **watch item**; propose if it repeats |
| About one posting, not a type of role ("recruiter already said no") | Ignore |

**Scope each rule to the narrowest thing the evidence supports.** Two declines over
a required merchandising tool mean "JD *requires* merchandising-tool experience",
not "avoid retail companies".

## Step 4 — Draft each proposal

Use the format in the memory file:

- **Guidance** — what `/apply` should do, in a line or two.
- **Applies when** — concrete signals in the title, JD, or location.
- **Surface-flag** — the `⚠` text to show if a match still surfaces.
- **Evidence** — company, the user's reason quoted exactly, date.
- **Touches rule** — which existing rule it reinforces or **contradicts** (the
  rubric, `title_filter.py`, `config.py`), or "none". Call out every contradiction,
  so approving it is a deliberate reversal.

Never invent evidence or tidy up a quote.

## Step 5 — Record, then ask

1. Write new themes under **Proposed — awaiting approval** and single soft reasons
   under **Watch items**. Do this first, so a run that stops early doesn't repeat
   itself next week.
2. Present the proposals, numbered, for a yes / no / edit on each.
   - **Live session:** ask in chat.
   - **Scheduled run:** draft one email to the user's own address
     **[needs Gmail]**, never send it. Without Gmail, leave them in the file and
     add a line to today's daily note. If nothing is new, write no email.

## Step 6 — Apply the answers (only when the user replies)

- **Yes** → move the entry to **Approved learnings** with `Approved: <date>`. It is
  live from the next `/apply` run.
- **Edit** → rewrite it, confirm the wording, then move it.
- **No** → move the theme to **Declined** in one line, so it isn't proposed again.

If the user wants a hard rule instead, that belongs in the `/apply` rubric or the
filter config. Make that change separately, and say that it will hide roles.

## Running it weekly

Once a week suits most searches. Run it by hand, or create a scheduled task in
Claude Code with the prompt `/rejection-learnings`. End every run with one line,
even when nothing changed:

`rejection-learnings: N reasons read, X proposed, Y watching, Z reinforced.`

## Don't

- Don't move anything to Approved without an explicit yes in the conversation.
- Don't edit the rubric, `title_filter.py`, or `config.py`.
- Don't propose a rule from a blank reason or from the automatic `Reason` column.
