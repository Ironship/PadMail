# PadMail

Gamepad-first World of Warcraft unified mailbox replacement addon with full mouse & keyboard support (WoW Forever `16001`, Classic Era, TBC Anniversary, WotLK Classic `3.4.5`/`3.80.2`, Cataclysm `4.4.2`, MoP `5.5.x`, and Retail `12.1`–`12.2`).

## Features

- **Unified Mailbox Replacement** — Replaces Blizzard's default mailbox with a single native WoW-styled dual-pane window (taint-free; includes a one-click **Blizzard UI** switch if you ever want the stock frame).
- **Incoming Mail & Inline Reader** — Browse incoming mail pages with `LT`/`RT`, read letters & AH invoices inline, collect individual attachments/gold (`X`), reply (`Y`), or delete/return with double-press safety.
- **Take All** — Fast, throttled batch looting of all eligible mail directly into your bags (always skips C.O.D. mail).
- **Take Only Money** — Loots gold/silver/copper across your entire inbox while leaving item attachments safely stored in mail.
- **Take Expiring** — Collects mail at or below your configurable day threshold (`1–29` days in `/pm` Settings) with a live warning badge and optional chat reminder.
- **Take AH Mail** — Collects Auction House sales, won auctions, outbid refunds, and expired/cancelled auctions while leaving personal/alt mail untouched.
- **Clean Empty Mail** — Safely deletes read, empty text-only mail (double-press confirmation; protects unread letters, GM mail, C.O.D., and pending AH payouts).
- **Free Bag Slot Reserve** — Stop looting items before your bags hit full while still allowing pure gold looting.
- **Unified Send Mail** — Live compose fields (`To:` combo input + Alts dropdown showing detected professions, `Subject`, `Message`), 12 square attachment slots, Gold/C.O.D. toggle with icons, 1-press batch attach (**Trade**, **BoE Gear**, **Consumables**, **Clear** with icons), **Send by Profession** 8-profession auto-routing tiles (colored for detected alts, grey if none; auto-targets highest-skill alt and attaches matching non-bound reagents & recipes), and quick gold buttons (`+1g`, `+10g`, `+50g`, `0g`) with native WoW coin icons.
- **3rd Tab: Settings & Profession Overrides** — Accessible right next to `Send Mail` (`Inbox | Send Mail | Settings`, cycled with `LB`/`RB`) and via `/pm` away from a mailbox, including **Override profession mails** with per-profession alt dropdown + optional manual nick input.
- **WoW Forever Two-Word Names & Zero-Taint Gamepad** — Full `RegionalUniqueNamesEnabled` (`First Surname`) alt & ruleset support, D-Pad / Left Stick 2D navigation, native controller button glyphs, automatic handoff to `ClassicConsoleGamepadUI` on-screen keyboard & ConsolePort, and full mouse support.
- **Auto-Open Bags & Gamepad Bag Focus** — Automatically opens your bags when visiting a mailbox (works with Blizzard default bags, Baganator, Bagnon, ElvUI, BetterBags; toggleable in Settings), includes a **Bags** button in the bottom tray, and lets you switch gamepad focus to Bags (`R3` / `RT` on Send Mail) and return (`R3` / `LT` / click) with zero taint.
- **All 12 WoW Locales** — Full translations for English (`enUS`/`enGB`), Polish (`plPL`), German (`deDE`), French (`frFR`), Spanish (`esES`/`esMX`), Portuguese (`ptBR`/`ptPT`), Italian (`itIT`), Russian (`ruRU`), Korean (`koKR`), Simplified Chinese (`zhCN`), and Traditional Chinese (`zhTW`) with live language switching and zero-idle-cost performance.

## Commands

- `/pm` or `/padmail` — Open Settings window (with live preview & simulator)
- `/pm take` — Start Take All
- `/pm money` — Start Take Only Money
- `/pm expiring` — Start Take Expiring
- `/pm ah` — Start Take AH Mail
- `/pm clean` — Clean Empty Mail
- `/pm stop` — Stop active collection
- `/pm show` — Toggle mailbox panel while at a mailbox
- `/pm blizzard` — Switch to Blizzard's stock mailbox UI for the current visit
- `/pm pad` — Print live gamepad binding diagnostics
