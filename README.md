# PadMail

Gamepad-first World of Warcraft unified mailbox replacement addon with full mouse & keyboard support (WoW Forever `16001`, Classic Era, TBC Anniversary, WotLK Classic `3.4.5`/`3.80.2`, Cataclysm `4.4.2`, MoP `5.5.x`, and Retail `12.1`–`12.2`).

## Features

- **Unified Mailbox Replacement** — Replaces Blizzard's default mailbox with a single native WoW-styled dual-pane window with Baganator-style **Left Side Icon Tabs** (`Inbox | Send Mail | Global Search | Settings`, cycled with `LB`/`RB`) and a one-click **Blizzard UI** switch.
- **Incoming Mail & Inline Reader** — Browse incoming mail pages with `R-Stick Left/Right`, read letters & AH invoices inline, collect individual attachments/gold (`X`), reply (`Y`), or delete/return with double-press safety.
- **Take All** — Fast, throttled batch looting of all eligible mail directly into your bags (always skips C.O.D. mail).
- **Take Only Money** — Loots gold/silver/copper across your entire inbox while leaving item attachments safely stored in mail.
- **Take Expiring** — Collects mail at or below your configurable day threshold (`1–29` days in `/pm` Settings) with a live warning badge and optional chat reminder.
- **Take AH Mail** — Collects Auction House sales, won auctions, outbid refunds, and expired/cancelled auctions while leaving personal/alt mail untouched.
- **Clean Empty Mail** — Safely deletes read, empty text-only mail (double-press confirmation; protects unread letters, GM mail, C.O.D., and pending AH payouts).
- **Free Bag Slot Reserve** — Stop looting items before your bags hit full while still allowing pure gold looting.
- **Unified Send Mail** — Live compose fields (`To:` combo input + paginated Alts dropdown showing detected professions, `Subject`, scrolled `Message`), 12 square attachment slots, Gold/C.O.D. toggle with icons, 1-press icon batch attach (**Trade**, **BoE Gear**, **Consumables**, **Clear**), compact `5x2` **Send by Profession** 9-profession auto-routing tiles (including Inscription), and quick gold buttons (`+1g`, `+10g`, `+50g`, `-1g`, `0g`).
- **Global Search Tab** — Cross-source realm item search across cached incoming mail, banks (PadBank) and bags (PadBag); unified all-character or per-character scope, source filter toggles, quality-bordered item grid with source mini-badges, and a paginated breakdown list with Shift+Click item links.
- **Native Blizzard Controls & Input-Mode Hints** — Native checkboxes, arrow/dropdown/close controls, crisp parchment panes and refreshed typography, plus live hints and tooltips that follow the active device (gamepad vs mouse & keyboard).
- **Settings & Profession Overrides** — Accessible from the right Side Tab and via `/pm` away from a mailbox, including **Override profession mails** with per-profession alt dropdown + optional manual nick input.
- **WoW Forever Two-Word Names & Zero-Taint Gamepad** — Full `RegionalUniqueNamesEnabled` (`First Surname`) alt & ruleset support, D-Pad / Left Stick 2D navigation with rounded golden selection borders, native controller button glyphs, automatic handoff to `ClassicConsoleGamepadUI` on-screen keyboard & ConsolePort, and full mouse support.
- **PadBag & PadBank Suite Synergy** — Automatically opens your bags when visiting a mailbox ([PadBag](https://github.com/Ironship/PadBag), Blizzard default bags, Baganator, Bagnon, ElvUI, BetterBags), docks cleanly side-by-side without overlapping, and lets you switch gamepad focus to Bags (`LT`/`RT`/`R3`) and back with zero taint. Companion addons: **[PadBag](https://github.com/Ironship/PadBag)** & **[PadBank](https://github.com/Ironship/PadBank)**.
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
