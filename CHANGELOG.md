# Changelog

## 0.3.0

- Added **Auto-open bags at mailbox** (`autoOpenBags = true`, configurable in Settings), a **Bags** button in the bottom tray, and zero-taint gamepad **Bag Focus Mode** (`R3` / `RT` on Send Mail to browse Blizzard Bags or Baganator and return with `R3`/`LT`/click).
- Added full localization for all World of Warcraft client locales: **English** (`enUS`/`enGB`), **Polski** (`plPL`), **Deutsch** (`deDE`), **Français** (`frFR`), **Español** (`esES`/`esMX`), **Português** (`ptBR`/`ptPT`), **Italiano** (`itIT`), **Русский** (`ruRU`), **한국어** (`koKR`), **简体中文** (`zhCN`), and **繁體中文** (`zhTW`), with live switching in Settings and localized Auction House sender matching.
- Extended `Fonts.lua` to handle Central European (`plPL`), Cyrillic (`ruRU`), and CJK (`koKR`/`zhCN`/`zhTW`) script fallbacks cleanly.
- Expanded `.toc` client support and Retail `C_Item.GetItemQualityColor` compatibility across Classic Era (`1.15.9`), WoW Forever (`1.60.1`), TBC (`2.5.6`), WotLK Classic (`3.4.5` & `3.80.2`), Cataclysm (`4.4.2`), MoP (`5.5.0`/`5.5.4`), and Retail Midnight (`12.1.x`–`12.2.0`).

## 0.2.1

- Fixed `C stack overflow` after sending mail: removed `ClearSendMail()` from `Send:ResetState()` (WoW fires `MAIL_SEND_SUCCESS` synchronously inside `ClearSendMail()`) and added a re-entrancy guard on `MAIL_SEND_SUCCESS`.

## 0.2.0

- Added automatic profession detection per alt (`C_SkillInfo`, `GetProfessions`, `GetSkillLineInfo`) across WoW Forever, Classic, and Retail.
- Added **Send by Profession** 4x2 quick-attach grid on Send Mail: colored tiles (with class dot) auto-address to the highest-skill alt and attach matching non-bound reagents & recipes; grey tiles indicate no alt detected; live banner & hover show target alt & skill.
- Added **Settings** as the 3rd bottom tab (`Inbox | Send Mail | Settings`) sharing a single DRY dual-pane UI with `/pm`, including **Override profession mails** with per-profession alt dropdown + optional manual custom nick input.
- Added **To:** combo input + Alts dropdown (showing class-colored alts with detected professions + manual typing option, `[Y]` shortcut on gamepad).
- Added native icons to **Quick Attach** (`Trade`, `BoE Gear`, `Consumables`, `Clear`) and **Mode: Gold / Mode: C.O.D.** buttons.
- Added full WoW Forever (`RegionalUniqueNamesEnabled`) two-word character name support (`First Surname`) and region/ruleset alt buckets (`EU-RP:Alliance`, etc.) with automatic cleanup of truncated legacy entries.
- Fixed multi-return `UnitClass("player")` capture so alt class colors save accurately for every class.
- Major performance & GC optimizations: partitioned `Panel:Refresh()` to the active tab with frame coalescing, eliminated per-frame refreshes while waiting for >50 mail `CheckInbox` cooldown, cached profession lookups, debounced `SKILL_LINES_CHANGED` outside combat, and reduced `Engine:Scan` & `Gamepad:SyncBridge` allocations.

## 0.1.0

- Initial release of PadMail: unified gamepad-first World of Warcraft mailbox replacement with full mouse & keyboard support.
- Dual-pane native WoW-styled **Inbox** (incoming mail list, `LT`/`RT` paging, inline mail & AH invoice reader) and **Quick Collect** batch engine: **Take All**, **Take Only Money**, **Take Expiring** (configurable 1–29 day threshold), **Take AH Mail**, and double-confirm **Clean Empty Mail**.
- Built-in C.O.D. protection, configurable free bag slot reserve, money-when-full fallback, and automatic pagination beyond 50 mails.
- Dual-pane **Send Mail** tab with live compose fields, 12 attachment slots, Gold/C.O.D. mode toggle, auto-recorded class-colored Alts & Recent contacts (with favorites), one-press category batch attach (**Trade**, **BoE Gear**, **Consumables**, **Clear**), and quick gold buttons (`+1g`/`+10g`/`+50g`/`0g`) using native coin icons.
- Zero-taint dual-layer gamepad capture & 2D navigation for WoW Forever (`16001`), ConsolePort & `ClassicConsoleGamepadUI` on-screen keyboard compatibility, native controller glyphs, and live-preview `/pm` Settings window in English and Polish.
