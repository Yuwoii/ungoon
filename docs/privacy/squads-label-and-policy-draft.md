# Squads: App Privacy label rows and privacy policy text (draft)

Status: **draft, Squads K1 (2026-12-14, NUC)**. Source: vault `05_Projects/Ungoon/11 Squads.md` §5, §6 and §8,
brief D7, PRD PR-1, PR-4, PR-5 and PR-6. Backend: migrations `20261214000100`–`20261214000300`,
`backend/privacy-allowlist.json`.

This file holds the rows and paragraphs that Squads add. It does not change the label table in
`docs/APPLE-ACCOUNT-DAY.md` §12 step 5 yet: merge these rows there when the owner fills in App Privacy (and drop
anything that is out of date there at the same time). Claims marked **UNVERIFIED** need a check before release.

## 1. What the server stores for Squads

All of it is in `backend/privacy-allowlist.json` with its type. No squad table has a module kind. No squad name and
no free text exist. The only text is the code hash.

| Data | Where | Grain | Who else sees it | Kept |
|---|---|---|---|---|
| Membership: squad, role (owner or member), join time | `squad_members` | timestamp | the other members (name, role); the owner also sees who would become owner next (who joined first, never the time) | until I leave |
| "Share my streak" (default on) and "Let my squad see my weekly answer" (default off) | `squad_members` | flag | nobody (the effect is visible) | until I leave |
| Weekly check-in: that I answered | `squad_week_checkins.week_start` | ISO week (a Monday), no time | the other members (this week only) | current week + 2 earlier weeks |
| Weekly mood (Good, Mixed or Rough) | `squad_week_checkins.mood` | ISO week | the other members, **only if I opted in**, and only after they answered themselves | as above; turning the opt-in off deletes it at once |
| My overall streak (longest current streak over all my modules, as a number, no module kind) | `squad_stats` | day (`as_of`) | the other members, if "Share my streak" is on | until I leave |
| Squad streak (weeks in a row everyone checked in) | `squads` | week | the members | while the squad exists |
| Cheers (who cheered whom, which day) | `squad_cheers` | day | the recipient (by push, in the 18:00 digest) | 14 days |
| Invite codes I created | `squad_invites` | SHA-256 hash only, expiry | the person I give the code to (sees my name only) | 1 day after expiry |
| That I was removed from a squad | `squad_removals` | day | nobody | 30 days |
| People I blocked | `user_blocks` | timestamp | nobody, never the blocked person | until I unblock or delete my account |
| Squad pushes (joined, Rough week, cheer, removed, week complete) | `notification_outbox` | day only | the recipient | deleted when delivered |

Never stored, never sent: which app, site, domain or category was blocked or opened; the module kind, level, lock
end or protection state; unlocks, tamper events, hard-moment messages; a stored time of day for a check-in or a cheer.

## 2. App Privacy label: rows to add or change

"Used for tracking": **No** for every row, as before. Purpose: **App Functionality** for every row.

| Apple data type | Collected? | Linked to user | Change for Squads |
|---|---|---|---|
| Contact Info → Name | Yes | Yes | Note: the display name is now shown to up to 7 other users (squad members), not only to the partner. |
| Identifiers → User ID | Yes | Yes | Unchanged; squad tables use the same account UUID. |
| Usage Data → Other Usage Data | Yes | Yes | Add: Weekly check-ins (that I answered, per week), cheers (counts and day), squad streak counts, my overall streak number. |
| Sensitive Info (or Health and Fitness) | Yes, **only for members who opt in** | Yes | Add: the Weekly mood (Good, Mixed, Rough). Declare it conservatively. Which Apple category fits best is **UNVERIFIED**; the owner already planned to declare the module kind as Sensitive Info. |
| User Content → Other | No | — | Squads have no free text, no chat and no squad name. Whether the display name alone counts as user-generated content for App Review 1.2 is **UNVERIFIED** (Report and Block are built anyway). |

Under GDPR Art. 9 and the Swiss revFADP, a weekly mood in an addiction-recovery app is probably health-adjacent
data (**UNVERIFIED**, a legal reading). It is stored only with explicit opt-in consent, can be withdrawn at any time
(the stored moods are deleted at once), and is never stored without it.

## 3. Privacy policy: paragraphs to add (English draft)

**Squads.** If you start or join a squad, the other members of that squad (at most 7 people) see your display
name and your role, whether you did this week's Weekly check-in, and, if you keep "Share my streak" on, your
longest current streak as a number. They do not see which modules you use, your protection levels, your unlocks or
anything about the apps or websites you block. Everyone in your squad will know that you use {{APP}}. A drop in your
shared streak can show that a relapse happened, but never which kind.

**Weekly mood.** Your Weekly check-in answer (Good, Mixed or Rough) is stored on our server only if you turn on
"Let my squad see my weekly answer". Squad members see it only after they answered themselves. With it on, a Rough
answer shows on the squad screen and sends your squad one notification that evening that you could use some
encouragement. If you turn the setting off, we
delete your stored answers at once. Without it, your answer stays on your phone.

**Cheers and squad notifications.** Cheers, the Rough-week note and the "week complete" message are delivered once a
day at 18:00 (Swiss time) rather than at the moment you act. We store no time of day for an answer or a cheer.
The squad screen itself is live, so a member who opens it before and after your answer can tell that you answered
in between. We keep these messages only until they are delivered.

**Invites, removal and blocking.** An invite code is stored only as a one-way hash and expires after 24 hours.
If the squad owner removes you, we keep the date for 30 days to stop an immediate rejoin. If you block someone, we
keep that until you unblock them or delete your account; the person you block is not told, and it never appears in
their data export.

**Recipients.** Add to the recipients list: "other members of your squad (display name, role, Weekly check-in
state, your weekly answer if you share it, your shared streak number)".

**Retention.** Weekly check-ins: the current and the two previous weeks. Cheers: 14 days. Expired invites: 1 day.
Removals: 30 days. Leaving a squad deletes your check-ins, cheers, shared streak number and open invites at once.

**Your rights.** "Export my data" includes your squad membership and settings, your Weekly check-ins, your shared
streak number, the invites you created (without codes), the blocks you made and how many cheers you sent and
received. "Delete account" removes all of it; if you owned a squad, the longest-standing member becomes its owner.

## 4. Open for the owner (no new question, already listed elsewhere)

- Sensitive Info versus Health and Fitness for the Weekly mood (decide together with the module-kind row).
- Policy URL and app name (the policy says {{APP}} until the name is decided).
