# Expres v2 — Bible hry

> Pracovní specifikace pravidel, ekonomiky a obsahu. Každé pravidlo a číselná hodnota je zde uvedena pouze jednou, aby šel dokument snadno upravovat.

---

## 1. Základ projektu

- **Žánr:** 50 % RPG správa cesty (zdroje, kostka, předměty, eventy) + 50 % výzvy (slovní, jazykové, kulturní, Activity).
- **Cílová skupina (v2):** Primárně 2 hráči (pár) nebo malá skupina přátel; **plně dvojjazyčná CZ / PL** verze.
- **Rozšiřitelnost:** Jádro a data jsou oddělené tak, aby šlo později odvodit odlehčenou párty verzi pro více hráčů (vypnutím nebo zjednodušením RPG zdrojů).
- **Parita platforem:** Fyzická deskovka (`print/`, `3D/`) i online aplikace (`app/`) používají totožná pravidla a stejná data z `data/`. Deskovka nevyžaduje mobil — stačí jedny **30s přesýpací hodiny**.

---

## 2. Globální konstanty (Balanc)

Všichni hráči bez ohledu na vylosovaný spoj začínají se **stejnými zdroji**.

```yaml
STARTOVNI_PENIZE: 4          # rozsah 0–15 (každý hráč začíná s platnou jízdenkou v kapse)
STARTOVNI_NERVY: 6           # maximum 10, minimum 0
STARTOVNI_SKLUZ: 0           # žetony Skluzu (rozsah 0–2+)
MAX_SKLUZ_PRESTUP_CIL: 1     # od 2 žetonů Skluzu na přestupu/v cíli ujíždí vlak (ztráta kola)
COOP_MAX_KOL: 18             # jízdní řád v Coopu: max. počet kol na dokončení trasy
KAPACITA_INVENTARE: 4        # max. počet karet předmětů u hráče (mimo jízdenku)

TIMER_KRATKY: 30             # 1 otočení přesýpacích hodin (mini-challenge z eventu / krátké karty / 0 Nervů v Duelu)
TIMER_HLAVNI: 60             # 2 otočení přesýpacích hodin (hlavní úkol kola)
CENA_DUEL_SABOTAZE: 2        # v Penězích (nebo zdarma při kritickém úspěchu na kostce)
```

---

## 3. Zdroje a inventář hráče

### Peníze
- Jednotná abstraktní měna (žetony), aby se při hře nepřepočítával kurz CZK/PLN (směna měny existuje jen jako hraniční event).
- **Zisk (Earning systém):** Hráči nezískávají peníze pasivně za zastávky, ale vydělávají **`+1 Peníz`** (max. `1` za kartu) za **výjimečný výkon** u hlavních úkolů — např. uhodnutí hned na 1. nápovědu, odpověď bez přečtení možností A/B/C, 3+ shody v Synchronizaci, odhad čísla do ±10 % nebo splnění Seřaď / Taboo / Activity do `30 s`.
- **Útrata:** Nákup předmětů ve Velkých uzlech, pokuty, doplatek za Skluz na přestupu, duelová sabotáž.
- **Stav `0`:** Hráč nemůže dobrovolně nakupovat. Povinnou platbu z eventu musí uhradit ztrátou `-2 Nervy`.

### Nervy (Energie)
- Psychická odolnost a únava cestovatele (`0–10`; v **Coopu** sdílený ukazatel **Nervy týmu** `6/10`).
- **Ztráta:** Pokažené eventy, noční čekání, platba Skluzu na přestupu, placení bez peněz.
- **Obnova:** Káva/jídlo, kritický úspěch kostkou.
- **Stav `0` (Zkrat):**
  - Hráč má **Nevýhodu (Disadvantage)** ke všem hodům kostkou (hází 2 kostkami a bere nižší výsledek; proti Výhodě z Legendárního předmětu se vyruší na normální hod 1 kostkou). Předměty z inventáře ale **smí** používat dál.
  - V **Duelu** má hráč s `0 Nervy` zkrácený čas na hlavní úkol z `60 s` na `30 s` (`TIMER_KRATKY`), dokud si neobnoví aspoň `1 Nerv`.
  - Pokud v **Coopu** klesnou **Nervy týmu** na `0`, tým okamžitě prohrává.

### Skluz (žetony Zpoždění)
- Sleduje aktuální skluz vlaku oproti jízdnímu řádu pomocí jednoduchých žetonů (`0`, `1`, `2+`).
- **Růst:** Pokažené eventy (`+1 Skluz`), vysazení při jízdě bez jízdenky (`+1 Skluz`).
- **Reset na přestupu:** Jakmile hráč v přestupní stanici vyřeší svůj Skluz (viz sekce 6), **Skluz se nuluje na `0`**, protože navazující vlak vyjíždí podle vlastního jízdního řádu.

### Inventář (Předměty)
- Hráč má slot na **Jízdenku** + max. **4 běžné předměty**.
- **Získávání:** Ve stanicích označených jako *Velký uzel* je odkrytá nabídka 3 karet předmětů ke koupi. Předmět lze získat i za kritický úspěch na kostce.
- **Sada předmětů pro MVP (10 druhů / 22 karet, rozdělené podle rarit):**

| Rarita | Předmět | Cena | Počet | Efekt |
| :--- | :--- | :---: | :---: | :--- |
| **Common** | *Termoska s kávou* | `1` | 3× | Jednorázově `+2 Nervy`. |
| **Common** | *Řízek v alobalu / Kabanos* | `1` | 3× | Jednorázově `+1 Nerv`, nebo odvrátí 1 event se spolucestujícím/davem. |
| **Common** | *Kapesní slovníček CZ/PL* | `1` | 3× | Jednorázový přehoz (`reroll`) u pokladny/průvodčího/jazyka, nebo ponechá `+1 Peníz` bonus i s A/B/C. |
| **Common** | *Místenka do tichého oddílu* | `1` | 3× | Jednorázově `+30 s` (1 otočení hodin navíc) na jakýkoli hlavní úkol nebo mini-výzvu. |
| **Rare** | *Powerbanka* | `2` | 2× | Trvalý bonus `+3` (`+2` u 2×D6) na přestup/navigaci/tech, chrání e-jízdenku a 1× smaže `1 Skluz` zdarma. |
| **Rare** | *Sluchátka s ANC* | `2` | 2× | Trvalý bonus `+3` (`+2` u 2×D6) na hluk/dav/noc a snižuje ztrátu Nervů z eventů o `1`. |
| **Rare** | *Flexi jízdenka* | `2` | 2× | Nahradí ztracenou jízdenku, nebo zahodí nepříjemný hlavní úkol a lízne nový. |
| **Rare** | *In Karta / PKP Věrnostní* | `2` | 2× | Jednorázově zdvojnásobí příští Earning bonus (`+1 Peníz` navíc) nebo zlevní nákup/sabotáž o `1`. |
| **Legendary** | *Soplica (PL)* | `3` | 1× | **Trvalá Výhoda (Advantage — 2 kostky, bereš vyšší)** na všechny hody; kdykoli lze vypít/odhodit pro `+3 Nervy`. |
| **Legendary** | *Basa piv (CZ)* | `3` | 1× | **Trvalá Výhoda (Advantage — 2 kostky, bereš vyšší)** na všechny hody + 1× za hru přeskočí libovolný event nebo Sabotáž bez hodu. |

---

## 4. Mapa ČR + PL a typy stanic

Každé políčko na herním plánu je **reálná železniční stanice** — na mapě nejsou žádná nepojmenovaná výplňová pole.

### Typy uzlů na mapě
1. **Běžná stanice** — standardní pole trasy. Pokud má na mapě nebo IDOS kartě symbol **`⚡` (Event)**, spouští na začátku kola kartu eventu; jinak je jízda klidná bez hodu.
2. **Velký uzel (`Obchod`)** — umožňuje na konci kola nakoupit předměty z nabídky. Pokud zde IDOS karta předepisuje přestup, vyhodnocuje se zde kontrola Skluzu.
3. **Provozní / Hraniční uzel (`⚡`)** — pevný provozní nebo hraniční event (přepřah lokomotivy, výměna vagónů, výměna čety ČD/PKP, kontrola jízdenek).
4. **Výhybka (Větvení trasy)** — místo, kde se trasa dělí na dvě větve stejné délky s jasným rozdílem rizika:
   - *Klidná větev:* bez symbolu `⚡`.
   - *Riziková větev:* má povinný symbol `⚡`, ale při jeho zvládnutí získá hráč odměnu (např. `+1 Peníz`).

---

## 5. Karty spoje (IDOS) a párový balanc

Na začátku hry se vylosuje **Karta spoje (IDOS)** vycházející z reálného vlakového spojení.

### Pravidla IDOS karet
- IDOS karta **nikdy nemění startovní zdroje hráče**.
- Určuje: **seznam stanic**, **místa přestupů**, **1 kolo povinného čekání v hlavním uzlu**, **pozice symbolů `⚡`**, **denní/noční úseky** a **regionální moduly karet**.
- **Délka spoje:** Pro MVP jsou spoje revidované na **11 kroků** (`10` jízdních přesunů + `1` kolo povinného čekání v uzlu), aby partie trvala svižných 30–45 minut.
- **Duelové párování (`Duel Pair`):** Pro Duel jedou týmy buď stejnou IDOS kartu, nebo spárovanou dvojici (`1A` / `1B`) se stejným počtem kroků, obchodů i symbolů `⚡`.

### Vzorová párová dvojice pro MVP (oba spoje = 11 kroků)

#### Spoj 1A: Denní expres `Lanškroun → Warszawa Centralna` (10 přesunů + 1 kolo čekání = 11 kroků)
- **Charakter:** Denní jízda s těsným přestupem z lokálky a provozní pauzou v Bohumíně na výměnu vagónů.
- **Regionální moduly:** `Ostrava`, `Warszawa`, `Hranice CZ-PL`.
- **Itinerář (obchody = 3, eventy `⚡` = 6):**
  - `0 (Start)` **Lanškroun** — startovní nádražní event `⚡`
  - `1` → **Rudoltice v Čechách** *(Přestup — kontrola Skluzu)*
  - `2` → **Zábřeh na Moravě** `⚡`
  - `3` → **Olomouc hl. n.** *(Velký uzel — obchod)*
  - `4` → **Ostrava-Svinov** `⚡`
  - `5` → **Bohumín** *(Hraniční uzel + obchod)*
  - `6` **[Čekání v uzlu Bohumín — 1 kolo]** *Přepřah lokomotivy a výměna přímých vagónů směr Warszawa (povinný provozní event `⚡` + uzlový úkol).*
  - `7` → *Výhybka:* **Chałupki** *(klidná větev)* **nebo Zebrzydowice** *(riziková větev `⚡` s odměnou `+1 Peníz` při úspěchu)*
  - `8` → **Katowice** *(Velký uzel — přestup + obchod)*
  - `9` → **Zawiercie** `⚡`
  - `10` → **Warszawa Zachodnia** *(předcílový chyták `⚡`: zmatek varšavských nádraží)*
  - `11 (Cíl)` → **Warszawa Centralna** *(kontrola Skluzu v cíli)*

#### Spoj 1B (Duel protějšek): Noční spoj `Gdańsk Główny → Ostrava hl. n.` (10 přesunů + 1 kolo čekání = 11 kroků)
- **Charakter:** Noční cesta přes Polsko s hutnou noční pauzou na nádraží ve Wrocławi před ranním přípojem na jih.
- **Regionální moduly:** `Gdańsk`, `Wrocław`, `Ostrava`, `Noční vlak`.
- **Itinerář (obchody = 3, eventy `⚡` = 6):**
  - `0 (Start)` **Gdańsk Główny** — večerní nádražní event `⚡`
  - `1` → **Tczew** *(noční úsek)* `⚡`
  - `2` → **Bydgoszcz Główna** *(noční úsek)*
  - `3` → **Poznań Główny** *(Velký uzel — obchod)*
  - `4` → **Leszno** *(noční úsek)* `⚡`
  - `5` → **Wrocław Główny** *(Velký uzel — přestup + obchod)*
  - `6` **[Čekání v uzlu Wrocław — 1 hutné noční kolo: 4 h na nádraží]** *Těžký noční nádražní event `⚡` + uzlový úkol pro nástup do ranního vlaku.*
  - `7` → **Opole Główne** *(ranní úsek)*
  - `8` → **Kędzierzyn-Koźle** *(Přestup — kontrola Skluzu)* `⚡`
  - `9` → **Racibórz**
  - `10` → **Bohumín** *(Hraniční uzel PL/CZ `⚡` + obchod)*
  - `11 (Cíl)` → **Ostrava hl. n.** *(kontrola Skluzu v cíli)*

---

## 6. Průběh kola (Core Loop)

Hráč má v každém kole šanci postoupit o 1 krok po svém itineráři. Eventy hrají o zdroje a nikdy samy o sobě neberou možnost odehrát hlavní úkol kola.

### Postup jednoho kola
1. **Fáze eventu (pouze na poli se symbolem `⚡` nebo při Duelové sabotáži):**
   - Leží-li před tebou soupeřova **Duelová sabotáž**, vyhodnoť ji **místo** běžného eventu (nikdy se neřeší dva eventy v jednom kole).
   - Otoč kartu eventu a hoď kostkou proti obtížnosti na kartě (+ bonusy předmětů):
     - *Úspěch:* Vyvázneš bez postihu.
     - *Kritický neúspěch (`1` na D20 / `2` na 2×D6):* Okamžitě aplikuješ plný postih **bez 30s záchranné mini-výzvy**.
     - *Běžný neúspěch:* Hrozí postih z karty (`-Peníze`, `-Nervy` nebo `+1 Skluz`). Můžeš ho zkusit odvrátit okamžitou **mini-challenge (`30 s`)** z balíčku Krizových výzev:
       - *Splněno:* Postih je odvrácen (nebo snížen dle karty).
       - *Nesplněno:* Aplikuje se plný postih.
2. **Hlavní úkol kola (Pohyb o 1 krok itineráře — `60 s` / při `0` Nervech v Duelu `30 s`):**
   - Lízni kartu z balíčku výzev (`Core + aktivní regiony`) a plň úkol (v uzlu povinného čekání plníš stejnou výzvu jako „uzlový úkol“).
   - *Úspěch:* Posun o `+1 krok` po itineráři. Pokud nová stanice vyžaduje přestup (nebo je cílem), ihned vyhodnoť **Kontrolu Skluzu**.
   - *Neúspěch:* Zůstáváš stát na stejném kroku **bez dalšího přičítání Skluzu**.
3. **Konec kola (Volitelné akce):**
   - Stojíš-li ve *Velkém uzlu (`Obchod`)*, můžeš nakoupit předměty.
   - V **Duelu** můžeš zaplatit `2 Peníze` (nebo využít kritický úspěch z kostky) a položit soupeři před příští kolo *Duelovou sabotáž*.

```mermaid
flowchart TD
    A["1. Začátek kola"] --> B{"Pole se symbolem ⚡<br/>nebo Duel sabotáž?"}
    B -- Ne --> F["2. Hlavní úkol kola (60 s)"]
    B -- Ano --> C["Otoč Event / Sabotáž a hoď kostkou (+ předměty)"]
    C -- Úspěch --> F
    C -- "Krit. neúspěch (1 / 2)" --> E2
    C -- "Běžný neúspěch" --> D["Krizová mini-challenge (30 s)"]
    D -- Splněno --> E1["Postih odvrácen / zmírněn"] --> F
    D -- Nesplněno --> E2["Plný postih na zdroje"] --> F
    F -- Úspěch --> G["+1 krok itineráře (na přestupu / v cíli kontrola Skluzu)"]
    F -- Neúspěch --> H["Zůstáváš stát (bez dalšího Skluzu)"]
    G --> I["3. Konec kola (nákup v uzlu / Duel sabotáž)"]
    H --> I
```

### Kontrola Skluzu (při příjezdu do přestupní stanice nebo do cíle)
- **`0` žetonů Skluzu:** Bez problému přestupuješ (nebo vítězíš v cíli).
- **`1` žeton Skluzu:** Zaplať `1 Peníz` nebo `1 Nerv` (případně 1× za hru smaž zdarma *Powerbankou*) — tím přípoj stihneš a **vynuluješ Skluz na `0`**. Pokud nezaplatíš, bereš to jako `2+ Skluz`.
- **`2+` žetony Skluzu (Ujetý vlak / Zpožděný příjezd):** Skluz se vynuluje na `0`, ale ztrácíš **příští 1 kolo** čekáním na další spoj (v cíli se výhra započítá až po odčekání tohoto trestného kola). V ztraceném kole se neřeší event ani hlavní úkol.

---

## 7. Kostkový modul (Vyměnitelná tabulka)

Karty uvádějí pouze štítek obtížnosti (`EASY`, `MEDIUM`, `HARD`, `EXTREME`). Pro playtest testujeme dva srovnatelné modely s podporou bonusů z předmětů:

| Obtížnost na kartě | **Model A (Výchozí):** D20 + předměty | **Model C (Alternativa):** 2×D6 + předměty |
| :--- | :--- | :--- |
| `EASY` | **8+** (65 %) | **6+** (72 %) |
| `MEDIUM` | **12+** (45 %) | **8+** (42 %) |
| `HARD` | **16+** (25 %) | **9+** (28 %) |
| `EXTREME` | **18+** (15 %) | **10+** (17 %) |

- **Kritické selhání / Critical Miss (`1` na D20 / `2` na 2×D6):** Vždy neúspěch (i s bonusy) a **okamžitý plný postih z eventu bez možnosti 30s záchranné mini-výzvy**.
- **Kritický úspěch (`20` na D20 / `12` na 2×D6):** Vždy okamžitý úspěch + **vyber 1 vyrovnanou odměnu**: **`+3 Nervy`**, náhodný předmět, nebo v Duelu *Sabotáž zdarma* / v Coopu **`+2 Peníze`**. *(Pozn.: Při přepnutí na 2×D6 se bonusy trvalých předmětů omezují na max. `+2`.)*

---

## 8. Systém karet

### 1. Karty hlavních úkolů (`Core` + `Regionální moduly`)
Před hrou se smíchá balíček `Core` (cca 65 % karet) s moduly z aktivních IDOS karet (cca 35 % karet). Hlavní úkoly jsou záměrně odlišené od 30s Krizových výzev — místo rychlého vyjmenovávání staví na tandemovém učení, tipování a komunikaci.

Každá karta má režim **`mode`**:
- **`tandem` (oboustranná karta CZ ↔ PL):** Jedna karta nese dvě nezávislé poloviny — `forCzPlayer` (zadání v češtině testující polštinu) a `forPlPlayer` (zadání v polštině testující češtinu).
  - *Pořekadlo (`idiom`) & Dialog (`dialogue`) & Slang (`slang`):* S volitelnými možnostmi A/B/C pro férový základ; odpověď **bez A/B/C** dává `+1 Peníz`.
  - *Falešný přítel (`false_friend`):* Vždy **1 záludné slovo** zasazené do vtipné věty v cílovém jazyce.
  - *Nádražní cedule / Hlášení (`station_sign`):* Praktická otázka k reálnému textu v cílovém jazyce.
  - *Tandem Taboo (`tandem_taboo`):* Popiš běžný pojem partnerovi přímo v jazyce, který se učíš.
- **`shared` (společná mechanika pro oba hráče):**
  - *Seřaď (`sort`):* 4 položky (města, vzdálenosti, velikosti). Bonus `+1 Peníz` za splnění do `30 s`.
  - *Tipni číslo (`estimate`):* Odhad v toleranci ±25 % (v Duelu vyhrává bližší). Bonus `+1 Peníz` za trefu do ±10 %.
  - *Vetřelec (`intruder`) & Pravda/mýtus (`true_false`):* Najít nepatřící prvek nebo odhalit mýtus (bonus za přesné zdůvodnění).
  - *3 nápovědy (`clues`):* Postupné čtení 3 nápověd k městu/místu; uhodnutí na **1. nápovědu** = `+1 Peníz`.
  - *Synchronizace (`sync`):* Oba napíšou 5 slov k tématu → 2 shody = úspěch, 3+ shod = `+1 Peníz`.
  - *Activity (`activity`):* Pantomima / kreslení / popis (`60 s`, do `30 s` = `+1 Peníz`).

**Pravidlo pro 1v1 Duel (`solo1v1`):** Všechny karty typu `activity`, `sync` a `tandem_taboo` mají povinně plnohodnotnou sólovou náhradu (např. Seřaď / Vetřelec / Tipni), protože v 1v1 bez spoluhráče nejdou hrát.

### 2. Karty eventů, Krizové výzvy (30 s) a Duelové sabotáže
- **Běžné eventy:** Jednotná šablona: **Kategorie** (`station`, `train_day`, `train_night`, `border`, `hub_wait`) + **Situace (CZ/PL)** + **Obtížnost & tag předmětu** + **Postih při neúspěchu** + **Tematický okruh mini-challenge** (`railway`, `language`, `travel_chaos`, `night_survival`).
- **Náhodné Krizové výzvy (`mini-challenges.json`):** Aby se záchranné výzvy u eventů neohrály, nejsou napsané natvrdo na kartě eventu, ale losují se podle tematického okruhu:
  - *Online (`app/`):* Aplikace vylosuje náhodnou nepoužitou 30s výzvu z příslušného okruhu.
  - *Fyzická deskovka (`print/`):* Všechny 4 okruhy se sdružují na 1 společný balíček **Krizových výzev** (4 barevné řádky na jedné kartě — lízneš horní kartu a čteš řádek podle okruhu eventu).
- **Balíček Duelových sabotáží (`duel_sabotage`):** Samostatný balíček. Při aktivaci sabotáže (`2 Peníze` nebo zdarma za kritický úspěch) si hráč lízne **2 karty**, vybere **1**, kterou položí před soupeře na jeho příští kolo (nahrazuje běžný event `⚡`), a druhou vrátí dospod balíčku. Základní archetypy sabotáží:
  - *Změna nástupiště:* test (`MEDIUM`, tag `tech`) → jinak `+1 Skluz, -1 Nerv`.
  - *Rozjařené kupé:* test (`HARD`, tag `audio` / `food`) → jinak `-2 Nervy`.
  - *Staniční rozhlas / Jazyková bariéra:* bez hodu kostkou zkrátí soupeři příští hlavní úkol na `30 s` (nebo vnutí druhý jazyk).
  - *Přísný revizor:* bez jízdenky rovnou `3 Peníze + 1 Skluz`; s jízdenkou test (`MEDIUM`, tag `lang`) → jinak `-1 Peníz, -1 Nerv`.

---

## 9. Herní režimy: Coop vs. Duel

| Prvek | **Coop (2+ hráči spolu)** | **Duel (1v1 nebo Týmy proti sobě)** |
| :--- | :--- | :--- |
| **IDOS karta** | 1 společná karta spoje. | Stejná karta spoje, nebo spárovaná dvojice (`1A` vs. `1B`). |
| **Pozice a zdroje** | Společná figurka, společné `Peníze`, `Skluz`, **Nervy týmu (`6/10`)** i společný inventář kupé. | Každá strana má vlastní figurku a oddělené všechny zdroje i inventář. |
| **Řešení výzev** | Hráči se po kolech střídají; u Activity jeden předvádí a druhý hádá. | V týmech hádají spoluhráči; v 1v1 se u `activity`, `sync` a `tandem_taboo` hraje `solo1v1` varianta z karty. |
| **Interakce** | Vzájemná výpomoc předměty před hodem kostkou. | Na konci kola lze zahrát *Duelovou sabotáž* na soupeře (`2 Peníze` nebo za kritický úspěch). |
| **Výhra / Prohra** | Výhra: dojet do cíle a vyřešit cílovou kontrolu Skluzu do `COOP_MAX_KOL` (`18` kol) a bez pádu Nervů týmu na `0`. | Výhra: první strana, která úspěšně dokončí cílovou kontrolu Skluzu (při shodě rozhoduje vyšší součet `Peníze + Nervy + hodnota vlastněných předmětů`). |

---

## 10. Struktura repozitáře a dat (`data/`)

- `docs/` — tato bible, pravidla pro tisk, záznamy z testování.
- `data/` — JSON soubory sdílené mezi `print/` a `app/`:
  - `config.json` — globální konstanty ze sekce 2 a tabulka kostek ze sekce 7.
  - `stations.json` — uzly mapy, souřadnice, typ uzlu (`obchod`, `event`) a propojení.
  - `idos-routes.json` — definice spojů, kroků, `duelPairId`, pozic `⚡` a regionálních modulů.
  - `items.json` — předměty, ceny a sjednocené pole `effects`.
  - `events.json` — karty eventů (`cz` / `pl`) s odkazem na tematický okruh `miniChallenge.pool`.
  - `mini-challenges.json` — náhodné 30s krizové výzvy rozdělené do 4 okruhů (`railway`, `language`, `travel_chaos`, `night_survival`).
  - `challenges/core.json` + `challenges/region-*.json` — karty hlavních úkolů (`tandem` / `shared`, vč. `solo1v1` varianty).
  - `validate-data.ps1` — automatický validátor JSON schémat, tagů, referencí a duelové symetrie.
  - `simulate-balance.ps1` — Monte Carlo simulátor balancu (PowerShell + C#) testující Coop, Duel, ekonomiku, itemy i raritní dopad.
- `print/` — generátor PDF archů z `data/` (karty, IDOS jízdenky, mapa).
- `app/` — webová verze hry čtoucí přímo `data/`.
- `3D/` — modely figurek vlaků a žetonů.

---

## 11. Rozsah MVP a 1. playtest

- **Obsah prototypu:** Mapa pokrývající `Spoj 1A` a `Spoj 1B`, `2` IDOS karty, `10` druhů předmětů (`4 Common`, `4 Rare`, `2 Legendary` — celkem 22 karet), `26` hlavních úkolů (`16 Core` + `10` regionálních), `16` eventů (vč. Bohumína, noční Wrocławi a `4` duelových sabotáží) a `22` krizových mini-výzev.
- **Co ověřit po 1. hře:**
  1. Je `11 kroků` ideální délka na 30–45 minut?
  2. Stačí startovní `4 Peníze` a `6 Nervů` spolu s Earning systémem (`+1 Peníz` za výjimečný výkon) a limitem `18 kol` v Coopu?
  3. Odsýpají žetony `Skluzu` a jedny `30s` přesýpací hodiny u stolu bez zdržování?

---

## 12. Backlog nápadů (odloženo po MVP)

- **Startovní volba tarifu (`0 / 2 / 4`):** Možnost zvolit na startu jízdu načerno, standard nebo 1. třídu s imunitou na vybrané eventy — odloženo jako případné budoucí rozšíření mimo základní balanc.
- **Hádanky jako speciální encounter:** Vlaková/nádražní hádanka na specifické situaci, jejíž vyřešení hráče odmění kartou předmětu do inventáře.
- **Tři slova, jedna historka:** Mini-improvizace ze 3 zadaných slov v cílovém jazyce (odloženo, dokud se nenavrhne férové hodnocení).
