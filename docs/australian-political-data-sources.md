# Australian Political & Government Data Sources

> Verified live 2026-11-24. This is the reference for the pre-wired OSINT data
> sources in SwiftMaestro. All of them are **public** sources. No credentials
> are needed except where noted.
>
> Companion to `docs/australian-kyc-datasets.md` (business identity/KYC).
> Related design: archived `Voting_Record_Monitoring` plan (Representatives,
> Divisions, Vote_Records, Policies).

---

## How to use these

Ask an OSINT agent in natural language. It has these native tools:

| Tool | What it does | Key needed |
|---|---|---|
| `entity_harvest` | Wikidata identity/positions + OpenCorporates companies/officers in one call | OpenCorporates |
| `ckan_search` / `ckan_records` | Discover and read data.gov.au datasets and datastore rows | No |
| `ckan_import_maestrodb` | Import a datastore resource into a MaestroDB table | No |
| `au_members` | Federal MPs/senators, party, electorate, term dates | No |
| `au_import_members` | Import federal/state members into MaestroDB | No |
| `au_divisions` | Live APH House divisions RSS (result, ayes/noes, motion, link) | No |
| `aec_elected` | Elected members from AEC results CSV | No |
| `tvfy_division_votes` | Per-MP vote stances in one division + linked bill | They Vote For You |
| `au_state_members` | Clean VIC and QLD state member lists | No |
| `lobbyist_search` / `lobbyist_import_maestrodb` | Federal / SA / QLD lobbyist registers | No |

**Secrets** (Settings → Secrets):
- `opencorporates-api` — account API token (OpenCorporates returns 401 without it).
- `theyvoteforyou-api` — free account API key from theyvoteforyou.org.au.

Wikidata, CKAN, OpenAustralia XML, APH feeds, AEC CSV and the lobbyist APIs all work anonymously.

---

## Source reference

### Federal parliament / votes

| Source | Endpoint | Notes |
|---|---|---|
| OpenAustralia XML mirror | `https://data.openaustralia.org.au/members/{representatives,senators,divisions,people}.xml` | No auth. Historical members included; current rows have `todate="9999-12-31"`. |
| APH divisions RSS | `https://www.aph.gov.au/house/rss/divisions` | No auth, but needs a browser User-Agent — default `curl` gets a WAF 403. Aggregate results only (no per-MP stances). |
| APH bills digest RSS | `https://parlinfo.aph.gov.au/parlInfo/feeds/rss.w3p;...Dataset:billsdgs...` | Bill titles + links. |
| APH Hansard XML | `https://www.aph.gov.au/api/hansard/link/?id=<parlinfo_id>&linktype=xml&fulltranscript=True` | `fulltranscript=True` is mandatory. Large XML. |
| They Vote For You API | `https://theyvoteforyou.org.au/api/v1/{people,divisions,policies}` | `?key=…` required. Divisions capped at 100/query; no pagination — narrow the date window. `divisions/:id` has `votes[]` (member + stance) and `bills[]`. |
| AEC results | `https://results.aec.gov.au/<election_id>/Website/Downloads/*.csv` | Election ids: 2025 `31496`, 2022 `27966`, 2019 `24310`. **First line is a metadata comment — skip it.** Uppercase surnames. |

### data.gov.au (CKAN 2.11)

Base is `https://data.gov.au/data/api/3/action/` — the bare `/api/3` path 404s.

- `package_search?q=…&rows=…` → dataset list; `package_show?id=…` → resources.
- `datastore_search?resource_id=…&q=…&limit=…&offset=…` → rows.
- Only resources with `datastore_active: true` have queryable rows; skip `HTML`/`website link`.
- `datastore_search_sql` has a hard 32,001-row ceiling — page with `datastore_search` for bulk loads.
- Useful datasets: **ASIC - Company Dataset** (`asic-companies`, resource `5c3914e6-413e-4a2c-b890-bf8efe3eabf2`), ASIC Business Names, ACNC Annual Information Statements, OAIC FOI statistics, federal electoral boundaries (Geoscience Australia ZIP).
- No structured federal donations or bills/divisions datasets on CKAN — use AEC/APH instead.
- Note: some "CSV" downloads are actually tab-delimited with a UTF-8 BOM.

### Lobbyist registers

| Jurisdiction | Endpoint | Format |
|---|---|---|
| Federal | `https://api.lobbyists.ag.gov.au/search/all` (POST JSON) | Clean JSON. Undocumented; request shape recovered from the site's Angular bundle, so it may change. |
| SA | `https://saglobbyistapi02prdaue.azurewebsites.net/api/lobbyist` | JSON wrapped in `$values`. |
| QLD | `https://lobbyists.integrity.qld.gov.au/_api/dpc_lobbyists` | Anonymous OData (`value[]`). |
| NSW | `https://lobbyists.elections.nsw.gov.au/whoisontheregister` | HTML only (all rows on one page). |
| VIC | `https://www.lobbyists.vic.gov.au/...` | HTML with embedded `:items` JSON. |
| WA | `https://www.lobbyists.wa.gov.au/` | Embedded `gridData.push(...)` JS. |

### State parliaments

| State | Member data | Votes/divisions |
|---|---|---|
| VIC | `https://povwebsiteresourcestore.blob.core.windows.net/lists/members.csv` (fresh, clean CSV) | PDF only |
| QLD | `https://data.parliament.qld.gov.au/api/members/current` (open JSON, `data[]`) | PDF only |
| NSW | Funnelback `search.parliament.nsw.gov.au/s/search.json?collection=pon1~sp-members...` (behind Cloudflare); Hansard API `api.parliament.nsw.gov.au` | PDF/XML, no structured division endpoint |
| SA | Members HTML only; Hansard API `https://hansardsearch.parliament.sa.gov.au/api/` | No division endpoint |
| WA | HTML only | PDF only |

There is **no structured state division/vote API** in any state — per-MP state voting records require parsing Votes & Proceedings / Hansard PDFs. Treat that as a future project.

---

## Mapping into MaestroDB

The starter base tables line up with these sources:

- **People** ← `au_members`, `aec_elected`, `entity_harvest`, ACNC
- **Organisations** ← `ckan_import_maestrodb` (ASIC/ACNC), `lobbyist_import_maestrodb`, OpenCorporates
- **Positions** ← OpenAustralia term dates, Wikidata SPARQL `p:P39` + P580/P582
- **Votes** ← `tvfy_division_votes` (per-MP stance + bill), `au_divisions` (aggregate)
- **Electorates** ← OpenAustralia `divisions.xml`, AEC division CSVs, Geoscience Australia boundaries
- **Financial Backers** ← lobbyist clients, donations disclosures (HTML/PDF — not yet wired)
- **Sources** ← every record should keep its source URL so findings stay checkable

The Profile view renders all of these through reverse relations without any political-specific UI code.

---

## Caveats

- Public-figure data only. The OSINT agent prompt explicitly forbids researching private individuals, family members or minors.
- Licensing: APH Hansard/debates © Commonwealth CC BY-NC-ND 3.0 AU; OpenAustralia's own lists CC BY-SA 2.5; most CKAN datasets CC BY 3.0 AU. Keep attribution with imported data.
- Undocumented endpoints (federal lobbyists, SA/QLD registers) can change without notice — the tools return clear errors rather than silently dropping data.
- Data is point-in-time. Always keep a source URL and date with imported records.
