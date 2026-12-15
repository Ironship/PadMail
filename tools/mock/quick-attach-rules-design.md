# PadMail — Quick Attach dla lockboxów + własne reguły wysyłki (design + mock)

**Pliki:**
- Interaktywny mock: [`quick-attach-rules-mock.html`](quick-attach-rules-mock.html) + dane językowe [`quick-attach-i18n.js`](quick-attach-i18n.js) (otwórz HTML w przeglądarce; można klikać przyciski, zakładki, wiersze reguł i edytor; język wybiera się w toolbarze albo przez `?lang=plPL`)
- Zrzuty stanów EN: [`shots/`](shots/) (`01-send-clean.png` … `11-settings-full-list.png`) oraz tłumaczenia: [`shots/i18n/`](shots/i18n/)

> Mock był propozycją UI/UX; funkcja została wdrożona w dodatku w wersji **v0.6.0** — różnice względem mocka i szczegóły implementacji opisuje [sekcja 10](#10-status-wdrożenia-w-dodatku-v060). Ikony w mocku to prawdziwe ikony WoW pobrane lokalnie do `tools/mock/icons/` (tylko na potrzeby prototypu).

---

## 1. Rekomendacja w skrócie

Nie robić osobno „Quick Attach dla lockboxów” i osobno „custom QA buttons”. To jeden mechanizm: **Quick Attach rule (reguła szybkiego załączania)**.

Jedna reguła odpowiada na dwa pytania:

1. **Co załączyć?** — wbudowany preset (`Lockboxes`, `Trade`, `BoE Gear`, `Consumables`) albo własny filtr (słowa kluczowe w nazwie + typ przedmiotu + minimalna jakość).
2. **Do kogo zaadresować?** — opcjonalnie: nie zmieniaj `To:` / auto-route (Rogue alt lub alt z profesją) / konkretny alt. Dodatkowo opcjonalny szablon `Subject`.

Z tego wynikają dwa poziomy funkcji:

- **Lockboxes jako wbudowana reguła (zero-config).** Nowy przycisk obok `Trade`, `BoE Gear`, `Consumables`; jedna press: ustawia `To:` na Rogue alta (jeśli istnieje) i załącza lockboxy/junkboxy. Bez Rogue alta: załącza przedmioty, nie ustawia `To:` i pokazuje bursztynowy komunikat. Routing i Subject można zmienić w edytorze.
- **Custom rules (max 5)** — własne przyciski Quick Attach z edytorem w `Settings → Mail Routing → Quick Attach`. Razem z wbudowanymi daje to maks. **10 przycisków** (5 stałych/edytowalnych + 5 custom), mieszczących się w 2 rzędach po 5.

Zakładka `Professions` w Settings zostaje bez zmian funkcjonalnych; nowa jest tylko druga pod-zakładka `Quick Attach` w prawym panelu.

![Send Mail — Lockboxes one-press](shots/02-send-lockboxes.png)

---

## 2. Send Mail — jak to wygląda i działa

### Pasek Quick Attach

- Kolejność: `Lockboxes`, `Trade`, `BoE Gear`, `Consumables`, `[custom 1..5]`, `Clear` (zawsze ostatni).
- 1–5 przycisków → jeden rząd na całą szerokość; 6–10 → **dwa wyrównane rzędy** (8 = 4+4, 9 = 5+4, 10 = 5+5). Przy 2 rzędach sekcja `SEND BY PROFESSION` przesuwa się o 30 px w dół; nadal zostaje ~72 px luzu nad `QUICK GOLD`.
- **Kropka w prawym górnym rogu** przycisku = reguła auto-adresuje do altu; kolor kropki = klasa odbiorcy (spójne z kafelkami profesji).
- **Mała ikona koła zębatego** przy nagłówku `QUICK ATTACH` → otwiera `Settings → Mail Routing → Quick Attach` (szybki dostęp do konfiguracji, także dla gracza na padzie).
- Tooltip (GameTooltip) pokazuje: nazwę, dokąd trafi (`Fills To: Elines (Rogue alt)` lub `No Jewelcrafting alt detected`), ile pasujących przedmiotów zostało w torbach, krótki opis matchowania i hint akcji.

### Semantyka kliknięcia reguły

| Routing w regule | Co robi klik | Gdy alt nie istnieje |
|---|---|---|
| `Leave To:` | Tylko załącza pasujące przedmioty; nigdy nie rusza `To:` | — |
| `Auto-route` → Rogue / profesja | Ustawia `To:` na rozwiązanego alta i załącza | Nie ustawia `To:` (czyści tylko wcześniej auto-ustawione `To:`), **załącza mimo to**, bursztynowy feedback: `No Jewelcrafting alt detected — attached 2 items. Pick To: manually.` |
| `Specific alt` | Ustawia `To:` na wskazanego alta (w pełnej wersji też custom nick) i załącza | Wybór z listy altów (w mocku 4 alty); self-mail blokowany przy zapisie, jak w override pickerze |

Dodatkowo:

- **Subject**: uzupełniany, gdy pole jest puste — najpierw szablon reguły (`Subject if empty`), inaczej nazwa pierwszego załącznika (jak dotychczas). Jeśli Subject został auto-uzupełniony przez PadMail, a mail został wyczyszczony (Clear / usunięcie wszystkich załączników), następna reguła może go nadpisać; ręcznie wpisany Subject nie jest ruszany.
- **Bezpieczeństwo podmiany źródła**: jeśli na mailu są już załączniki z innej reguły / kafelka profesji i nowa reguła ma innego odbiorcę (lub auto-route nie potrafi go rozwiązać), poprzednie załączniki są czyszczone (tak jak dziś robi `AttachProfession` przy zmianie profesji), razem z auto-ustawionym Subject. Jeśli odbiorca jest ten sam — dokładamy. Przy czyszczeniu resetowane jest tylko auto-ustawione `To:`; ręcznie wpisane `To:` zostaje (nie dotyczy reguły, która z powodzeniem rozwiązuje własnego odbiorcę — wtedy zgodnie z tooltipem ustawia `To:` na swojego altą). Ręcznie wpisany `Subject` nigdy nie jest nadpisywany przez auto-Subject.
- Reguły `Leave To:` (oraz `Trade`/`BoE`/`Consumables`) tylko **dopisują** załączniki i nie ruszają `To:`.
- Nadal obowiązuje: max 12 slotów, tylko przedmioty mailable (`isBagItemBound`), pomijanie zablokowanych slotów, czyszczenie kursora, bez nowych chronionych akcji (zwykłe `Button`y, zero `SetAttribute` / zmian w taint).
- **Brak auto-send**: reguła przygotowuje maila (To + załączniki + Subject), ale wysyłka zostaje ręczna. Auto-send ewentualnie kiedyś, jako osobna, świadoma opcja.

![Send Mail — custom rule Recipes](shots/03-send-recipes-custom.png)

---

## 3. Lockboxes — dlaczego to preset, a nie zwykły filtr

W WoW **nie ma** klasy ani podklasy „lockbox”:

- np. `Ornate Bronze Lockbox` (4632) to `classID = 15` (Miscellaneous), `subclassID = 4` (Other) — czyli ten sam koszyk co masa innych śmieci,
- nazwy są zlokalizowane, więc filtr `name contains "lockbox"` nie działa na kliencie PL/DE/RU,
- część lockboxów nie ma „lockbox” w nazwie (np. `Locked Artifact Case` 186160).

Dlatego preset `lockboxes` działa tak:

1. **Allowlist itemID** — jawna lista seed z kategorii Lockboxes + Junkboxów (wszystkie ery; **nie zakresy**, bo np. `4635` to questowy amulet `Hammertoe's Amulet`, a nie lockbox):
   - lockboxy: `4632, 4633, 4634, 4636, 4637, 4638, 5758, 5759, 5760, 31952, 43622, 43624, 45986, 68729, 88567, 116920, 121331, 169475, 179311, 180522, 180532, 180533, 186160` (Locked Artifact Case)`, 186161, 190954, 191296, 204307` (wariant Ornate Bronze Lockbox)`, 220376, 262432, 264475`,
   - junkboxy: `16882, 16883, 16884, 16885, 29569, 43575, 63349, 88165, 106895`.
   - Świadomie pomijamy `239248` (Scarlet Junkbox z Season of Discovery) — to BoP-owy junkbox z questów otwierany normalnie, nie lockpickingiem.
   - Seed warto zweryfikować per klient/flaga (część pozycji to wersje sezonowe/Remix); BoP i tak odfiltruje `isBagItemBound`. Nowe ID dopisujemy przy patchach.
2. **Fallback** (tylko gdy itemID nie jest na liście): dla `classID == 15` (podklasa bywa `0` „Junk” albo `4` „Other” — nie filtrujemy po podklasie) sprawdzić nazwę (lockbox / junkbox / strongbox / … per locale) lub jednorazowo przeskanować ukrytym tooltipem linię „Requires Lockpicking”. Wynik cache’owany per itemID — skan bagów przy każdym kliknięciu nie robi tooltipów.

To rozwiązanie jest niezależne od języka klienta i działa dla przedmiotów bez „lockbox” w nazwie. Świadomie **nie** łapiemy ogólnych „Box”, „Chest”, „Coffer” etc., żeby nie załączyć skrzynki questowej czy pudełka z jedzeniem.

---

## 4. Custom sending rule — co jest w edytorze

Edytor to popup (ok. 456 px, strata `DIALOG`, jak dzisiejszy override picker): zamykanie `X` / `Cancel` / `Esc` / kliknięcie w tło (`GLOBAL_MOUSE_DOWN`), w `UISpecialFrames`, a `hostFrame.pmPopup` wskazuje popup, więc gamepadowe `CollectNodes` samo zbiera pola popupu.

### Custom rule (nowa / edytowalna)

- **Button label** (1–18 znaków) + **Icon** (paleta 12 ikon: lockbox, zioło, zwój, mikstura, zbroja, klejnot, tkanina, ryba, ruda, enchant, jedzenie, znak zapytania).
- **MATCH ITEMS** (kryteria łączone AND, w obrębie grupy OR):
  - `Name contains` — do 6 słów kluczowych oddzielonych przecinkiem, case-insensitive (`LowerUTF8`), dopasowanie do nazwy przedmiotu **w języku klienta** (hint w UI to tłumaczy). Puste = brak warunku nazwy.
  - `Item type` — chipy: `Any`, `Consumable` (0), `Trade Goods` (7), `Recipe` (9), `Gem` (3), `Equipment` (2,4), `Container` (1), `Misc` (15), `Quest` (12). `Any` = brak warunku typu; można wybrać wiele.
  - `Minimum quality` — `Any`, `Common+`, `Uncommon+`, `Rare+`, `Epic+`.
  - **Live preview** `MATCHES IN BAGS NOW`: ikony + liczba + nazwy (max 2 + `+N more`), liczony z tych samych danych co `attachMatching`, bez ruszania przedmiotów. Brak kryteriów → podpowiedź zamiast pustego wyniku.
- **RECIPIENT ROUTING**: `Leave To:` | `Auto-route` | `Specific alt`.
  - `Auto-route`: dropdown `Rogue alt (Lockpicking)` + 9 profesji; obok zielony chip z rozwiązaniem (`● Jadowity · Inscription 275`) albo bursztynowy (`No Jewelcrafting alt detected`).
  - `Specific alt`: dropdown altów (kolor klasy); w pełnej wersji także custom nick / picker jak w override.
- **Subject if empty** — opcjonalny tekst (max 60); puste = pierwszy załącznik.
- **Walidacja**: label wymagany; minimum jedno kryterium matchowania (keyword lub typ); max 6 keywords; max 5 custom rules; self-recipient zablokowany.
- **Delete rule** — double-confirm (pierwszy klik uzbraja na 3 s, drugi usuwa) — spójne z resztą PadMail.

### Built-in Lockboxes (edytowalny w ograniczonym zakresie)

- Label, ikona i matcher są read-only (`Smart preset: Lockboxes & Junkboxes`).
- Edytowalne: routing (domyślnie `Auto-route → Rogue alt`) i `Subject if empty` (domyślnie `Lockboxes`), plus `Reset to defaults`.
- Brak Delete.

![Settings — Quick Attach](shots/04-settings-quick-attach.png)
![Rule editor — custom rule](shots/05-editor-custom-rule.png)
![Rule editor — built-in Lockboxes](shots/06-editor-lockboxes-rule.png)

---

## 5. Settings — układ

Prawy panel (322 px wewnątrz) dostaje nagłówek `MAIL ROUTING` i segmentowany przełącznik:

- **`Professions`** — istniejący master toggle `Override profession mails` + 9 wierszy. Wiersze trzeba ścisnąć z 27 px na 24 px kroku (22 px wysokości), żeby pod-zakładka się zmieściła; nadal czytelne, hint na dole bez zmian.
- **`Quick Attach (n)`** — lista wszystkich przycisków Send Mail (bez `Clear`, które jest zawsze przypięte na końcu):
  - `Lockboxes` — edytowalny (ołówek), tag np. `Rogue · Elines`,
  - `Trade`, `BoE Gear`, `Consumables` — `Built-in` + kłódka, nieklikalne, przygaszone,
  - custom rules — edytowalne, tag routingu po prawej (`Inscription · Jadowity`, `Tailoring · Tkaczka`, `Just attach`, albo bursztynowe `No Jewelcrafting alt detected`).
- Stopka: `+ New rule` + licznik `n / 5 custom` + hint `Pick a rule to edit it. Clear stays pinned last.`
- 9 wierszy (4 built-in + 5 custom) × 28 px = 252 px; z nagłówkiem i stopką mieści się w 352 px bez scrolla. Przy 5/5 przycisk `+ New rule` jest nieaktywny.

---

## 6. Implementacja w Lua — punkty zaczepienia

### 6.1. Dane (`Core.lua`)

```lua
-- PadMailDB.sendRules[realmKey] — per ns.RealmKey(), spójnie z profOverrides
-- (specific alt należy do realm/frakcji; matchery są uniwersalne)
-- [realmKey] = {
--   lockboxes = { route = { mode = "auto", auto = "rogue" }, subject = "Lockboxes" },
--   custom = {
--     { id = "r1", label = "Recipes", icon = "Interface\\Icons\\INV_Scroll_03",
--       keywords = { "pattern", "plans", "formula", "technique" },
--       classes = { [9] = true }, minQuality = 0,
--       route = { mode = "auto", auto = "inscription" },
--       subject = "Inscription recipes" },
--   },
--   nextId = 2,
-- }
```

- `DEFAULTS.sendRules = {}`; leniwe `ns.GetSendRules()` tworzy domyślny wpis dla bieżącego `ns.RealmKey()`.
- Analogicznie do `ns.GetProfessionOverride` / `ns.SetProfessionOverride`: `ns.GetSendRules()`, `ns.SaveRule(rule)`, `ns.DeleteRule(id)`.
- `ns.ResetDefaults`: warto zachować custom rules (jak `alts`/`profOverrides`), a resetować tylko opcje wbudowanego Lockboxes — do decyzji, ale utrata własnych reguł przy resecie byłaby bolesna.

### 6.2. Rozwiązywanie odbiorcy (`Core.lua`)

- `ns.ResolveRogueRecipient()` — najnowszy (`lastSeen`) alt z `class == "ROGUE"`, z wykluczeniem siebie; zwraca `{ recipient, class }`.
- `ns.ResolveRuleRecipient(route)`:
  - `mode == "none"` → `{}`,
  - `mode == "specific"` → nazwa + klasa jeśli znana; `IsSelfName` blokuje,
  - `mode == "auto"` → `auto == "rogue"` → `ResolveRogueRecipient()`, w przeciwnym razie `ns.ResolveProfessionRecipient(auto)` (istniejące, respektuje override gdy włączony).
- Wspólny helper „zmiana źródła”: `Send.lastSource` / `Send.lastSourceRecipient` zastępuje (lub uzupełnia) `lastProfKey` — dzięki temu reguły i kafelki profesji nie mieszają sobie załączników.

### 6.3. Matcher (`Send.lua`)

Dziś `attachMatching(self, predicate, emptyMsg)` woła `predicate(classID, subClassID, quality, bindType)`. Potrzebujemy nazwy i itemID:

- `ns.Compat.GetItemInfo(link or itemID)` już jest wołane w `attachMatching` — obecnie wynik nazwy jest wyrzucany (`local _, _, infoQuality, ...`). Wystarczy wyciągnąć `infoName` i przekazać kontekst:

```lua
local ctx = {
  itemID = itemID, name = infoName or (link and link:match("%[(.-)%]")) or "",
  classID = classID, subClassID = subClassID or 0,
  quality = quality, bindType = bindType,
}
if predicate(ctx) and not isBagItemBound(bag, slot, isBound) then ...
```

- `itemMatchesCategory` dostaje `ctx` (albo zostaje opakowane); `keywords` porównywać po `ns.Compat.LowerUTF8(name)` (słowa kluczowe normalizować przy zapisie).
- `isLockboxItem(itemID, name)` — najpierw set ID (O(1)); fallback (nazwa / tooltip) tylko dla `classID == 15`, z cache per itemID.
- Nowe `Send:RunRule(rule)`:
  1. policz pasujące, jeszcze niezałączone przedmioty (jeśli 0 → feedback, nic nie czyść),
  2. rozwiąż routing, wykonaj bezpieczną podmianę źródła,
  3. ustaw `To:` jeśli reguła ma odbiorcę (i nie jest unresolved),
  4. załącz przez wspólny `attachMatching` (max 12),
  5. uzupełnij Subject jeśli pusty (lub odśwież własny auto-Subject, gdy mail był wyczyszczony),
  6. ustaw `sendFeedback` (zielony / bursztynowy) i odśwież panel.
- W `Panel.lua` śledzić `subjectAuto` (czyszczone przy ręcznej edycji `Subject:`) oraz `toAuto` (czyszczone przy ręcznej edycji `To:`) — tak jak w mocku; bez tego nie da się odróżnić własnego auto-Subjectu / auto-odbiorcy od wpisanych ręcznie.
- `Send:ClearAttachments`, `Send:ResetState`, `Send:OnSendSuccess` czyszczą też `lastSource` / `lastSourceRecipient`.
- W `Panel.lua`: przyciski Quick Attach generowane z listy reguł (już bez hardkodowanych 4), gear → `Panel:SelectTab("settings")` + `settingsView:SetSubtab("quickattach")`.

### 6.4. Settings (`Settings.lua`)

- `BuildView`: w prawym panelu pod-zakładki `Professions` / `Quick Attach`; `view.subtab`, `view:SetSubtab(name)`.
- Lista reguł: wiersze jako `Button` (edytowalne) / zwykłe `Frame` (built-in fixed); przy 9 wierszach wszystko mieści się bez scrolla.
- Edytor: jeden popup `RuleEditor` na `UIParent` (`DIALOG`, level 100+), `hostFrame.pmPopup = editor` na czas otwarcia; własne dropdowny (auto-route / specific alt) w stylu istniejącego pickera; `EditBoxy` z `pmHighlightFrame` i obsługą `OnScreenKeyboardOpen` / `NotifyInputActivity` / `SyncBridge` jak w override pickerze.
- `Settings:OnCombatChanged` zamyka też RuleEditor (jak picker). `PAD2` w `Gamepad:Attach` zamyka najpierw `pmPopup`.

### 6.5. Lokalizacja (`Locale.lua` + mock we wszystkich 11 językach)

- `Locale.lua` ma 11 tabel (`enUS`, `plPL`, `deDE`, `frFR`, `esES`, `ptBR`, `itIT`, `ruRU`, `koKR`, `zhCN`, `zhTW`), po 325 kluczy każda (305 kluczy bazowych + 20 z `CROSS_SEARCH_LOCALES`), z aliasami `enGB→enUS`, `esMX→esES`, `ptPT→ptBR`.
- **Mock jest przetłumaczony na wszystkie 11 języków.** Język wybiera się w toolbarze (`Language:`) albo przez `?lang=plPL` / `?lang=deDE` / … (kody jak w `Locale.lua`; aliasy `enGB→enUS`, `esMX→esES`, `ptPT→ptBR` obsługuje `Locale.lua`, więc w mocku wybierasz locale bazowe). Zmiana języka resetuje stan demo i odtwarza scenariusz z `#hash` (stan nie jest zapisywany).
- Istniejące stringi (70 kluczy: etykiety pól, przyciski, Settings, prompt bar, nazwy profesji, opisy Quick Attach, komunikaty) są brane **1:1 z `Locale.lua`** i generowane do `quick-attach-i18n.js`. Nowe stringi to **111 kluczy `qa*`** (Quick Attach / edytor / tooltipy — dodane do `Locale.lua`) oraz **16 kluczy `demo*`** (tylko toolbar i dane demo mocka), wszystkie przetłumaczone na 11 języków i sprawdzone pod kątem tych samych placeholderów `%s`/`%d` co EN.
- Nazwy przedmiotów w torbach demo też są lokalizowane (to **dane mocka** — w grze nazwy pochodzą z klienta, a `Name contains` dopasowuje nazwy w języku klienta; słowa kluczowe demo są dobrane tak, by pasowały do lokalnych nazw w każdym języku).

**Wyniki audytu tłumaczeń (11 języków × 11 stanów UI):**

- **Znaleziony i naprawiony błąd w istniejącym `Locale.lua`:** PL `optOverrideProfMails` miał angielskie `"Override profession mails"` → zmienione na `"Ręczne adresowanie profesji"` (mock używa tej samej wartości). Poza tym 0 brakujących kluczy, 0 niezgodności placeholderów, 0 pozostałości angielskich poza terminami uniwersalnymi (`Alt`, `BoE`, `C.O.D.`, `Auto`, skróty profesji).
- Wszystkie 11 języków przechodzi test interakcji (Lockboxes → Recipes → Gems → Clear → Cloth → kafelek Tailoring → Settings → edycja/usunięcie/nowa reguła → zmiana języka w toolbarze): 0 błędów konsoli, 0 brakujących obrazków, 0 niepodstawionych `%s`/`%d`.
- Modal edytora mieści się w oknie (dół ≤ 474 px) w każdym języku, także z komunikatem walidacji; prompt bar nie wychodzi poza 724 px; 10 przycisków Quick Attach w 2 rzędach zostawia 72 px luzu nad `QUICK GOLD`.
- **Poprawki layoutu wymuszone przez tłumaczenia:** kolumna nazwy profesji w Settings Professions `.pname` poszerzona 90→100 px (RU „Инженерное дело”, DE „Lederverarbeitung” bez ucięcia); ES `Subject if empty` skrócone do „Asunto si vacío” (wcześniej 3 px poza kolumnę 94 px).
- **Świadome elipsy** (pełny tekst w `title`/tooltipie): linia preview w edytorze (`.pv-text`), tag routingu w wierszu listy (`.rr-tag`) oraz `tray-status` przy długim ostrzeżeniu „brak altu” w PL/DE/FR/ES/PT/IT/RU/KO/ZH (np. RU „…Укажите Кому: вручную.”). W realnym dodatku warto taki komunikat dodatkowo wypisać w czacie (`ns.Print`) albo skrócić.
- Polskie brzmienia dopracowane m.in.: „Skrzynki z łupów, skrzynki złomiarza…”, quality „Zwykły+ / Niezwykły+ / Rzadki+ / Epicki+”.
- Zrzuty przetłumaczone: `shots/i18n/` — `pl/de/ru-{send,settings,editor}.png` (2x) oraz `fr/es/pt/it/ko/zhcn/zhtw-{send,editor}.png` (1x).
- **Uwaga:** nowe tłumaczenia są autorskie i spójne terminologicznie z `Locale.lua`; przed wydaniem warto zlecić native speakerom przegląd (szczególnie KO/ZH oraz nazwy przedmiotów demo, które są wyłącznie danymi mocka).

---

## 7. Przypadki brzegowe (uwzględnione w mocku / do przetestowania)

- Brak Rogue alta → Lockboxes nadal załącza; `To:` nie jest ustawiane (auto-ustawione `To:` z poprzedniej reguły jest czyszczone, ręcznie wpisane zostaje), bursztynowy feedback (`09-send-gems-no-alt.png` pokazuje ten stan na regule Gems z brakującym Jewelcrafting altem).
- Auto-route nieznaleziony po wcześniejszej regule → poprzednie załączniki wyczyszczone, `To:` wyczyszczone jeśli było auto-ustawione; ręcznie wpisane `To:` zostaje (user świadomie wybrał odbiorcę).
- Wszystkie 12 slotów zajęte / brak pasujących / wszystkie pasujące już załączone → osobne komunikaty, bez czyszczenia.
- Przełączanie `Recipes → Cloth` (różni odbiorcy: Jadowity → Tkaczka) czyści poprzednie załączniki; `Cloth → Tailoring tile` (ten sam odbiorca: Tkaczka) dokłada `Pattern: Runecloth Gloves` bez czyszczenia.
- Nowy, nieznany lockbox z patcha → wpadnie przez `Name contains` w custom rule; można też dopisać ID do presetu.
- `Item type: Any` + puste keywords → walidacja blokuje zapis (reguła nigdy nie mogłaby nic złapać).
- Wartości `quality`: `Any` = 0 (bez warunku), `Common+` = 1, `Uncommon+` = 2, `Rare+` = 3, `Epic+` = 4.

---

## 8. Proponowana kolejność wdrożenia

1. **Etap 1 — Lockboxes jako szybki win:** preset matchera (ID + cache), `ResolveRogueRecipient`, `Send:RunRule` dla Lockboxes, przycisk w istniejącym rzędzie Quick Attach (5 przycisków w jednym rzędzie), tooltip, feedback. Bez zmian w Settings.
2. **Etap 2 — silnik custom rules + Settings:** pod-zakładka `Quick Attach`, lista, edytor popup, walidacja, limity, lokalizacja.
3. **Etap 3 — opcjonalne rozszerzenia:** szablony body, `itemLevel` / `exclude keywords`, reorder reguł, ikona z linku itemu, włącz/wyłącz pojedyncze przyciski (np. ukrycie Lockboxes).

---

## 9. Otwarte decyzje

- Czy `Lockboxes` ma mieć możliwość całkowitego ukrycia (nie tylko zmianę routingu)? W mocku nie ma — prościej; dodanie `enabled` to 1 pole i 1 toggle.
- Czy `Reset defaults` ma kasować custom rules, czy je zachować (rekomendacja: zachować, resetować tylko opcje wbudowanego Lockboxes)?
- Czy auto-route w custom rules ma respektować globalny `Override profession mails` (tak w mocku/propozycji), czy zawsze brać najlepszego alta z profesją?
- Limit 5 custom rules: wystarczający? Ogranicza go głównie wysokość listy w Settings (10 wierszy nie zmieści się bez scrolla) i czytelność. Technicznie 3. rząd przycisków (15 przycisków) jeszcze by się zmieścił (~42 px luzu nad `QUICK GOLD`), 4. rząd byłby już ciasny — zwiększenie limitu wymagałoby scrolla listy i przemyślenia 3. rzędu.
- Czy długie bursztynowe komunikaty (np. brak altu dla reguły) mają być dodatkowo wypisywane w czacie, skoro w trayu w niektórych językach są ucinane elipsą?

---

## 10. Status wdrożenia w dodatku (v0.6.0)

Funkcja jest zaimplementowana w plikach `Core.lua`, `Send.lua`, `Panel.lua`, `Settings.lua` i `Locale.lua`. Poniżej świadome różnice względem mocka oraz decyzje podjęte przy wdrożeniu:

- **Lockboxes — matcher**: jawna allowlista itemID (lockboxy + junkboxy, bez `4635` i `239248`) + konserwatywny fallback po zlokalizowanej nazwie **tylko dla `classID == 15`**, cache per itemID. Nie ma skanowania ukrytym tooltipem linii „Requires Lockpicking” — allowlista ID załatwia znane lockboxy bez „lockbox” w nazwie (np. `186160`), a nowe/przyszłe przedmioty można złapać regułą custom `Name contains`. Rdzenie nazw są zawężone, żeby nie łapać zwykłych skrzyń (np. PL `skrzynk` zamiast `skrzyn`, FR `coffre-fort` zamiast `coffre`, bez ES/PT `cofre`).
- **Wybór odbiorcy w edytorze**: zamiast dropdownów są cykliczne przyciski (klik lub D-Pad Lewo/Prawo; `pmStepChoice`):
  - `Auto-route`: `Rogue alt` + 9 profesji; domyślnie `Rogue alt` dla wbudowanego Lockboxes i `Inscription` dla nowej reguły custom (przy edycji istniejącej reguły bez zapisanego auto-celu też `Inscription`).
  - `Specific alt`: kontakty z `ns.GetContacts()` (alty, ostatni odbiorcy, ulubione), z pominięciem własnej postaci. Brak swobodnego wpisywania nicku w v0.6.0 (nie ma go też w mocku); walidacja blokuje self-mail.
- **Edytor reguł**: jeden popup `RuleEditor` na `UIParent` (`DIALOG`, level 100, drzewo podnoszone do +8), w `UISpecialFrames`, z `hostFrame.pmPopup` dla gamepada. Wysokość: custom 450 px (rośnie o 23 px na każdy dodatkowy rząd chipów ponad 2 — np. przy dłuższych tłumaczeniach), built-in Lockboxes 366 px. Edytor custom ma 12 ikon, 9 chipów typów (2–3 rzędy), minimum quality (`‹`/wartość/`›`), podgląd dopasowań odświeżany z debounce 0.12 s. `Delete` ma double-confirm z 3 s rozbrojeniem; `Reset to defaults` w Lockboxes przywraca wartości tylko w szkicu (trzeba zapisać `Save`). `Save` customa zapisuje od razu i zamyka popup.
- **Domyślny Subject Lockboxes**: w DB trzymany jako `nil`, gdy użytkownik nie zmienił domyślnego (żeby podążał za językiem UI); jawnie pusty zapisuje się jako `""`. `Reset defaults` (globalny) zachowuje reguły custom i resetuje routing/subject wbudowanego Lockboxes dla wszystkich realmów.
- **Lista Quick Attach w Settings**: 9 wierszy (25 px wysokości, krok 27 px), stałe wbudowane `Trade`/`BoE`/`Consumables` są nieedytowalne, przygaszone, oznaczone tagiem `Built-in` i pomijane przez nawigację padem (zamiast osobnej ikony kłódki). Licznik customów jest dopisywany do etykiety pod-zakładki jako `Quick Attach (n)`. Przy 5/5 `+ New rule` jest nieaktywny.
- **Pasek Quick Attach**: 4 wbudowane + do 5 custom + `Clear` (zawsze ostatni) = maks. 10 przycisków w puli; 1–5 → jeden rząd, 6–10 → dwa wyrównane rzędy; sekcja `SEND BY PROFESSION` przesuwa się o 30 px w dół. Kropka routingu jest widoczna tylko dla rozwiązanych tras; `Clear` ma osobny tooltip (`qaTipClearHint`).
- **Silnik wysyłki**: wspólny `Send:RunSendRule` dla reguł i `Send:RunProfessionTile` dla kafelków profesji, ze wspólnym śledzeniem źródła (`lastSource` / `lastSourceRecipient`). Kolejność: najpierw sprawdzenie limitu 12 slotów i dopasowań w torbach (bez żadnych zmian przy braku dopasowań), potem rozwiązanie trasy, bezpieczna podmiana źródła (czyści załączniki i auto-Subject przy zmianie efektywnego odbiorcy, w tym na nierozwiązany), ustawienie `To:` (nierozwiązana trasa czyści tylko wcześniej auto-ustawione `To:`), załączenie i uzupełnienie Subject. Ręcznie wpisane `To:`/`Subject:` nie są nadpisywane przez auto-Subject; rozwiązana reguła nadpisuje `To:` swoim altem (jak w mocku).
- **Lokalizacja**: do `Locale.lua` dodano 111 kluczy `qa*` w każdej z 11 tabel (łącznie 305 kluczy bazowych + 20 z `CROSS_SEARCH_LOCALES` = 325 na tabelę; sprawdzone zgodności placeholderów `%s`/`%d`). `tools/mock/quick-attach-i18n.js` zawiera dodatkowo `qaErrNoSpecific`.
- **Weryfikacja**: logika Core/Send (routing, walidacja, zapis/usuwanie, `ResetDefaults`, matcher lockboxów, podmiana źródła, Subject/To auto) oraz ścieżki UI (pasek Quick Attach, pod-zakładki Settings, edytor built-in/custom, walidacje, usuwanie, picker, standalone `/pm`, nawigacja padem po popupie) przeszły testy w lokalnym harnessie Lua z zamockowanym API WoW. Nie były wykonywane testy w prawdziwym kliencie gry — przed szerokim wydaniem warto przeklikać scenariusze w kliencie (Retail + Classic/Forever) i przyjrzeć się szerokościom tekstów w dłuższych językach (PL/DE/RU).
