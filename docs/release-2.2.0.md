# 2.2.0: little commons, contact conditions, places on a map (proposal, 2026-12-28)

Asked for by the owner on 2026-12-28. Approved the same day; being built. No analytics in this release.

## 1. "demora is now part of little commons"

- One sheet, once, the first time an existing user opens 2.2.0. New installs
  never see it (setup marks it as seen).
- It comes before the LEVEL perk card, which waits for a later open. Never two
  pop-ups in one open. Not shown over setup, the upgrade welcome or recovery.
- Text: **demora is now part of little commons** / "little commons is a home for
  small, free apps with open code. No ads, no accounts, no tracking." / "Nothing
  changes in your app. Your rules, waits and contacts stay as they are."
- Buttons: **Continue** and **See little commons** (opens littlecommons.org).
  Closing it any way counts as seen. Marked as seen when it appears.

The bottom of You also gets **also by little commons**: dian, abcdash, dot
remote and so la with their logos, then "little commons website". Below it, contact, source
code and privacy are icons; the version and Credits stay as text. The layout is the
same in every little commons app. Plain links, built into the app: nothing is loaded
and the links carry no codes. All four pages were live on 2026-12-28.

The always-on rules are now called **Block app deletion**, **Block adult
websites** and **Website blocker** (they were App deletion, Adult websites and
Websites).

## 1a. The opening

On a fresh start demora opens with the little commons bird, drawn in one line and
opening into the name (about two seconds, a tap skips it). The file is the same in
every little commons app: change it there, not here. It never plays when coming
back to demora, nor when a widget, link or notification opened it. demora loads and
applies rules underneath; the once-only sheets wait for it. The system launch
screen has the same plain background; it follows the iPhone's light or dark
setting, so a different choice in demora shows one frame of the other.

## 1b. The confirmation code goes out by itself

Adding an email contact emails the code at once (it used to wait for the
30-second check, so the page still offered "Send confirmation code"), and the
page opens ready for the code. It counts as sent only once the server accepted
it. A failed send shows why and is retried up to five times with growing gaps;
"Resend code" always works.

## 2. When a contact can approve

Each trusted contact gets **Can approve**: *Anytime* (today's behavior) or *Only
when…*, with up to four conditions that must all be true:

| Condition | Choices |
| --- | --- |
| Country | I'm in / I'm **not in** |
| Place | I'm at / I'm **not at** |
| Days, time | on these days / between these times |

Example: Mom · only when I'm not in Mexico.

### How it works
1. Tap to skip a wait. A contact with conditions shows them under the name.
2. When you ask that contact, demora checks the conditions once. Location is
   read only if a place or country needs it, and never stored or sent.
3. Met: the request goes out as today. It expires after one hour, as today.
4. Not met or can't tell (location off, close to a border, clock changed): the
   contact can't be asked now, with the reason. Other ways still work.

| # | Decision | Why |
| --- | --- | --- |
| R1 | Check when you **ask**, not when they answer | Approvals can arrive while demora is closed. Checking then would need "Always" location. The one-hour expiry bounds it |
| R2 | Can't tell counts as **not allowed** | Turning location off must not be a way around it |
| R3 | Adding a first condition, or adding one more, is stricter. Any other edit or removal is less strict and waits | Same rule as contact permissions |
| R4 | Condition changes can **never be skipped early**, by anyone | Already true of what a contact may skip. Removing a contact and adding them again without conditions is still possible, and that add can be skipped like any other: the owner chose to keep this (2026-12-28), since contacts are one of several ways to skip |
| R5 | The engine rechecks: a request records the exact conditions it passed; if they changed since, the approval doesn't count. Requests to conditioned contacts older than an hour are refused in the engine too | A stale approval can't skip a wait |
| R6 | Covers extra-time requests too, app and email contacts | One rule per person |
| R7 | One emailed code goes to all email contacts asked, so each of them must pass | The code doesn't say who used it |
| R8 | The contact isn't told the conditions or your location | Private |
| R8b | "Not in" also needs to know which country you are in | At sea or in a gap of the bundled borders it can't tell, so it doesn't pass |
| R9 | "Not in" exists only here, not in When & where rules | There it would make free time too easy to get |

Model: `TrustedContact.approvalConditions` (absent = anytime, so saved contacts
don't change); action `setContactConditions`. Reuses `ConditionEvaluator` with
its strict (free-time) reading; "not in" passes only on a clear *not met*.
Unreadable conditions fail closed, never to "anytime".

## 3. Choose a place on a map

In the place editor, next to "Set to where I am now": **Choose on a map**.

- Search for an address or place, pick a result, or move the map under the pin.
- The circle shows the size. A slider sets it, 100 m to 25 km.
- No location permission needed. Works for When & where rules and for contact
  conditions. Existing places keep their size.

| # | Decision | Why |
| --- | --- | --- |
| R10 | Replaces C12 (no address search) and C10 (2 km cap) | The owner asked for both. A saved rule still waits before it applies |
| R11 | Stops at 100, 250, 500 m, 1, 2, 5, 10, 25 km | A whole city fits; for more, use a country |
| R12 | One line on the map: "Apple Maps loads this area and gets what you search for." | Honest: it's the only new network use. Your position isn't sent by demora |

Known limit: in mainland China Apple Maps shifts its coordinates by a few hundred
metres, so a small place chosen on the map there can be off; standing at it and
tapping "Set to where I am now" is exact.

Before release: the privacy policy (little commons site, EN + ES) needs the map
sentence, and App Privacy answers get rechecked.

## 4. Order
1. Pop-up. 2. Map place picker. 3. Contact conditions: engine and tests, then
screens. Then all 44 languages, full checks, a fresh review, and a phone build
for the owner to try. Nothing is pushed without approval.

Not included: conditions on passwords and phrases, any-of groups, location in
the background.
