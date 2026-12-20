# PadMail

Gamepad-first World of Warcraft unified mailbox replacement addon with full mouse & keyboard support — built for **WoW Forever (`16001`)**, **Classic Era (`1.15.9`)**, **TBC Anniversary (`2.5.6`)**, **WotLK Classic (`3.4.5` / `3.80.2`)**, **Cataclysm Classic (`4.4.2`)**, **MoP Classic (`5.5.0` / `5.5.4`)**, and **Retail (`12.1.5` / `12.1.7` / `12.2.0`)**. Version `0.6.17` (GPL-3.0).

Part of the **Pad Suite**: **[PadBag](https://github.com/Ironship/PadBag)** · **[PadMail](https://github.com/Ironship/PadMail)** · **[PadBank](https://github.com/Ironship/PadBank)** · **[ClassicConsoleGamepadUI](https://github.com/Ironship/ClassicConsoleGamepadUI)**.

## Features

- **Unified Mailbox Window & 5 Left Side Tabs** — Replaces Blizzard's default mailbox with a native WoW-styled dual-pane window featuring protruding **Left Side Icon Tabs** (`Inbox | Send Mail | Contacts | Global Search | Settings`, cycled with `LB`/`RB`), Blizzard Options → AddOns launcher, Addon Compartment click, and a one-click **Blizzard UI** switch.
- **Inbox Summary & Split-Pane Inline Reader** — 6 rows per page with live **Inbox Summary Pill** (mail count, collectable gold, attachments, C.O.D. count), right-click quick-loot, borderless hover action icons (`read`, `take`, `money`, `detach`), and a **Split-Pane Inline Reader** showing AH invoices, scrollable body (`R-Stick Up/Down`), adaptive attachment grids (`6×2`, `8×2` for Retail 13–16 items, or `12×1`), and `2×2` footer (`Take Mail`, `Reply`, double-confirm `Delete`/`Return`, `Close`). C.O.D. purchases require a 4-second double-press confirmation per slot.
- **Fast Batch Looting & Safety Controls** — Bottom 5-pill **Quick Collect Bar** (auto-dimmed at `0`):
  - **Take All** — Throttled collection across the inbox (always skips C.O.D.).
  - **Money Only** — Loots gold/silver/copper (optional auto-take on open) leaving items stored safely.
  - **Expiring** — Collects mail at or below your threshold (`1–29` days) with live badge & chat warning.
  - **AH Mail** — Collects Auction House sales, won auctions, outbid refunds, and expired/cancelled mail.
  - **Clean Empty** — 4s double-confirm deletion of read empty text-only mail (protects unread mail when enabled, GM mail, C.O.D., and pending AH payouts).
  - **Free Bag Slot Reserve** (`0–16`) — Stops looting items before bags fill while optionally still looting gold.
- **Unified Send Mail & Single-Row Quick Attach** — `To:` combo box + paginated dropdown + quick contact filter chips (`All`, `Alts`, `Fav`, `Met`), `Subject:`, scrolled `Message:` (`Tab`/`Shift+Tab` cycle, `Ctrl+Enter` send), `6×2` attachment slots (right-click detach, drag-and-drop, native right-click bag attach via `SetSendMailShowing`), manual **Gold / Silver / Copper** numeric inputs + Quick Gold (`+1g`, `+10g`, `+50g`, `-1g`, `0g`) + Gold/C.O.D. mode (4s double-confirm for gold/C.O.D.), **single-row Quick Attach bar** (up to 10 compact icon tiles + `Clear`), and `5×2` **Send by Profession** 9-profession tiles (including Inscription).
- **Quick Attach Rules & Smart Lockboxes** — Built-in **Lockboxes** preset (ID allowlist + localized name fallback) auto-routes to your most recently seen **Rogue alt** on the realm (or attach-only / custom recipient). Add up to **5 custom rules** with label, icon, up to 6 keywords, item-type chips, min quality, live bag-match preview, auto/specific routing, and `Subject if empty` template. Built-in Trade, BoE Gear, and Consumables rules included.
- **Contacts Tab & Recently Met Finder** — Searchable address book (`All`, `Fav`, `Alts`, `Saved`, `Met`, 8/page) with favorites, 60-character notes, protected alts, 4s double-confirm delete, `[X]` instant Send Mail, and event-driven **Recently Met** Party/Raid discovery (up to 100 entries, cross-realm `Name-Realm` & WoW Forever `First Surname` names).
- **Global Search Tab** — Cross-source search across cached **Incoming Mail (`PadMail`, incl. optimistic alt sends) + Banks (`PadBank`) + Bags (`PadBag`)**, with `Unify characters` toggle, corner source badges, Source Legend, tooltip breakdowns, and `Shift+Click` chat links.
- **Settings, Profession Overrides & Live Themes** — Dual-pane Settings opened from the left **Settings** side tab, Blizzard Options, or `/pm` away from a mailbox (live bag-match preview lives inside the Rule Editor). Includes **Collection & Safety**, **Interface & Language** (4 live themes: Classic, Modern, Transparent, Midnight; `15–100%` opacity slider; `75–135%` panel scale; `75–150%` font scale), and **Mail Routing** (`Professions` overrides + `Quick Attach` rule editor). 5s **Reset defaults** preserves alts, contacts, met list, overrides, cache, and custom rules (resets Lockboxes per realm).
- **Pad Suite & Universal Bag Sync** — Auto-opens bags at the mailbox (**PadBag** with two-way `autoOpenBags` sync, Blizzard bags, **Baganator**, **Bagnon**, **Combuctor**, **ElvUI**, **BetterBags**), docks side-by-side without overlap, yields to **ConsolePort** & **ClassicConsoleGamepadUI**'s on-screen keyboard, and switches focus with `LT`/`RT`/`R3`.
- **11 Translation Tables (14 WoW Locale Codes)** — `enUS`/`enGB`, `plPL`, `deDE`, `frFR`, `esES`/`esMX`, `ptBR`/`ptPT`, `itIT`, `ruRU`, `koKR`, `zhCN`, and `zhTW` with live switching and CJK font probing.

## Controls (Gamepad & Keyboard)

- **D-Pad / Left Stick:** 2D spatial navigation with row/list wrap
- **`A` (`PAD1`):** Activate / click / focus EditBox / step option
- **`B` (`PAD2`):** Clear EditBox focus → close popup → stop batch → close Reader → close window
- **`X` (`PAD3`):** Inbox: Take Mail / Stop / Take All · Send: Submit Send Mail · Contacts: Send Mail to selected contact
- **`Y` (`PAD4`):** Inbox: Reply / Take Only Money · Send: toggle `To:` dropdown (or favorite when open) · Contacts: toggle favorite
- **`LB` / `RB`:** Cycle the 5 side tabs
- **`LT` / `RT` / `R3`:** Open bags & toggle gamepad focus between Mail and Bags
- **`L3`:** Quick zone jump (list ↔ Reader, or left ↔ right pane)
- **`R-Stick`:** Left/Right pages lists; Up/Down scrolls Reader body `±48px` (or pages lists)
- **Keyboard compose:** `Tab`/`Shift+Tab` cycles fields, `Enter` advances/commits, `Ctrl+Enter` sends, `Esc` closes popups/window.

## Commands

- `/pm` or `/padmail` (`config`, `settings`, `opt`) — Toggle Settings window
- `/pm show` (`toggle`) — Toggle mailbox panel while at a mailbox
- `/pm take` (`all`) — Start Take All
- `/pm money` (`gold`) — Start Take Only Money
- `/pm expiring` (`exp`) — Start Take Expiring
- `/pm ah` (`auction`) — Start Take AH Mail
- `/pm clean` (`empty`) — Clean Empty Mail
- `/pm stop` — Stop active collection
- `/pm blizzard` (`classic`) — Switch to Blizzard's stock mailbox UI for this visit
- `/pm pad` — Print live gamepad binding diagnostics
- `/pm dbgdrop` — Print `To:` dropdown hover/strata diagnostics

## Supported Versions

Classic Era `1.15.9` (`11509`), WoW Forever (`16001`), TBC Anniversary `2.5.6` (`20506`), WotLK Classic `3.4.5`/`3.80.2` (`30405`, `38002`), Cataclysm Classic `4.4.2` (`40402`), MoP Classic `5.5.0`/`5.5.4` (`50500`, `50504`), Retail `12.1.5`/`12.1.7`/`12.2.0` (`120105`, `120107`, `120200`).

GPL-3.0 licence. Source & issues: [github.com/Ironship/PadMail](https://github.com/Ironship/PadMail)
