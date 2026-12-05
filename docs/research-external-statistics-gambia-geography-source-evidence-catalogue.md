# External Statistics — The Gambia Geography Source Evidence Catalogue

**Status:** RESEARCH INVENTORY — CANDIDATES ONLY; NO AUTHORITY OR EDITION APPROVED  
**Research date:** 5 December 2026  
**Decision dependency:** GOV-05; ownership/approval dependencies GOV-01 and GOV-02; licensing dependency GOV-04  
**Related records:** Geography system identity/edition decision proposal; Geography Authority and Edition Governance Decision Record  
**Safety boundary:** Documentation and public-source review only. No source has been ingested into the shared catalogue, no boundary file has been downloaded/imported, no authority or edition has been approved, and no database, SQL, RLS, RPC, permission, hosted or production setting has been changed.

## 1. Purpose and scope

This catalogue records publicly discoverable evidence about potential Gambian geography sources relevant to the external-statistics module. It is intended to help an authorised reviewer ask the right institution for the authoritative instrument, current edition, official boundary files, code lists, publication history and reuse terms.

It is **not** a list of approved canonical geography systems. The word “candidate” means that a source merits further documentary verification for a defined use. An institution may be authoritative for one geography domain but not another:
- Gambia Bureau of Statistics (GBoS): official statistical classifications, census statistical areas and statistical reporting.
- Independent Electoral Commission (IEC): electoral boundaries and legally assigned local-government boundary functions.
- Department of Lands and Survey (DLS): national geospatial, surveying, cartographic and land-survey functions, subject to verification of its exact statutory mandate and datasets.
- Ministry of Lands and Regional Government and its relevant departments: local-government and physical-planning policy/administration.
- UN geospatial listings and international boundary repositories: discovery, reference or comparison sources; not substitutes for a Gambian authority's approval.

A dataset may be official for its stated purpose without being appropriate for a different purpose. Electoral wards are not automatically statistical areas; census enumeration areas are not automatically administrative jurisdictions; land parcels are not village boundaries.

## 2. Evidence grading

Use the following internal research labels; they are not final catalogue lifecycle states:

- **E1 — official institutional/primary evidence located:** an official institutional website, official publication or legal text was found.
- **E2 — mandate evidence located, scope still needs confirmation:** a law or official mandate supports a role, but exact data product, edition and geography scope remain unverified.
- **E3 — discovery/secondary evidence:** a UN or reputable third-party listing identifies a possible source or dataset; it is not authority approval.
- **E4 — unresolved:** material evidence such as the actual boundary dataset, edition identifier, effective date, metadata or licence has not been established.

A source is not “verified” merely because a web page is accessible. For approval, the decision record requires the exact issuing body, its mandate for the geography type, a named edition, the original publication or Gazette instrument, code/hierarchy documentation, temporal semantics, provenance and licensing/attribution evidence.

## 3. Candidate source register

### GMB-GEO-001 — Gambia Bureau of Statistics (GBoS)

**Potential domain:** official statistics; population and housing census; statistical reporting areas; census settlement directories and thematic statistical outputs.  
**Evidence located:**
- Official GBoS download catalogue lists the 2024 Population and Housing Census and other statistical products: https://www.gbosdata.org/downloads/ — E1.
- The 2024 Census preliminary report says the first digital census was conducted in May/June 2024, following GIS technologies and a mapping exercise; it describes detailed territorial distribution and thematic reports, including a directory of settlements: https://www.gbosdata.org/downloads/157-2024-population-and-housing-census — E1.
- The report's list of figures/tables includes population density maps by LGA and population, household, compound and building tables by LGA: https://www.gbosdata.org/downloads-file/544-2024-gphc-preliminary-report — E1.
- GBoS statistical concepts and definitions material describes GBoS as the principal government body coordinating statistical policy, definitions, classifications and methods across the National Statistical System, under the Statistics Act 2005: https://www.gbosdata.org/downloads-file/228-the-gambia-compendium-of-statistical-concepts — E1/E2.
- The 2018 Data and Microdata Dissemination Policy describes GBoS as the prime statistics authority and its role coordinating official-statistics production, management and dissemination: https://data.gov.gm/wp-content/uploads/2024/09/Data-and-Microdata-Dissemination-Policy-for-The-Gambia-2018.pdf — E1/E2.

**What this supports:** GBoS is a strong candidate institutional source for official statistical definitions, census outputs, census statistical geography and settlement-directory evidence. The 2024 census is an identifiable publication/release family; the preliminary report is a specific publication artifact.

**What this does not yet prove:** the exact authority and edition for administrative boundaries; the official codes and geometry for every LGA/district/village; whether census enumeration-area boundaries or GIS layers are publicly distributable; the definitive status of the preliminary report relative to later final outputs; and the licence/reuse conditions for boundary files, maps, settlement lists and microdata.

**Required follow-up evidence:** the Statistics Act 2005 current consolidated text; GBoS confirmation of the relevant statistical geography authority; 2024 census geography technical report/metadata; official LGA/district/settlement code lists; GIS layer package and edition/release notes; census geography effective/reference date; corrections; licensing and attribution terms; and confirmation of whether a final report supersedes the preliminary report.

**Interim classification:** E1/E2 candidate for statistical definitions and census products; E4 for an approved geography boundary edition. Not approved.

### GMB-GEO-002 — Independent Electoral Commission (IEC)

**Potential domain:** electoral constituencies, wards and electoral boundary instruments; local-government boundary demarcation where assigned by law.

**Evidence located:**
- IEC official “About” page states that its mandate includes demarcating boundaries for national and local government elections: https://iec.gm/about/ — E1.
- The Local Government Act 2002 text states that Local Government Area boundaries are demarcated by the IEC on request of the responsible department, published in the Gazette, and that the IEC divides areas into districts and wards through Gazette orders subject to the Act's approval process: https://extranet.who.int/cpcd/sites/default/files/public_file_repository/GMB_Gambia-The-Local-Government-Act_2002.pdf — E1/E2.
- IEC's 2026 voter-registration statistics provide a dated publication with constituency-level figures and show 53 constituencies: https://iec.gm/registration/registration-statistics/total-number-of-registered-voters-by-constituency-2026/ — E1 for the statistical publication, not a boundary geometry edition.
- IEC identifies the constitutional and electoral-law framework under which it operates: https://iec.gm/ — E1.
- National Assembly website describes the current electoral system and 53 constituencies: https://assembly.gm/about/elections — E1 as institutional context; boundary source still needs to be the IEC's legally issued material.

**What this supports:** IEC is a strong candidate issuing authority for electoral geography and, under the Local Government Act provisions located, for particular LGA/district/ward demarcation functions. The legal instrument and Gazette publication are essential evidence, not optional metadata.

**What this does not yet prove:** which exact current boundary order/edition is in force for each LGA, district, ward or constituency; whether the 2026 constituency statistics correspond to a newly changed boundary edition; whether downloadable GIS polygons exist; and the exact legal status of any non-Gazetted web map or data table.

**Required follow-up evidence:** current consolidated Local Government Act and Elections Act; Gazette notices/orders for each relevant geography type; approved schedules and amendments; official IEC code/name/parent lists; boundary maps and geospatial files; date each boundary took legal effect; correction/supersession history; and reuse/licensing terms.

**Interim classification:** E1/E2 candidate for electoral and legally assigned local-government boundary functions; E4 for specific approved current boundary editions. Not approved.

### GMB-GEO-003 — Department of Lands and Survey (DLS) / Ministry of Lands and Regional Government

**Potential domain:** national geospatial reference, surveying, cartography, land survey, topographic and cadastral mapping; physical planning coordination through relevant ministry departments.

**Evidence located:**
- Government of The Gambia directory identifies the Ministry of Lands and Regional Government and lists the Department of Lands and Survey, Department of Physical Planning, Directorate of Local Government and other agencies: https://gambia.gov.gm/ministry-of-lands-and-regional-government/ — E1.
- The UN Geospatial Information Section's Gambia Second Administrative Level Boundaries profile identifies the Department of Lands and Surveys as the National Geospatial Information Authority, gives its Banjul postal address, but currently lists no geospatial datasets and no contact: https://salb.un.org/en/data/gmb — E3 (UN institutional discovery listing; seek direct national confirmation).
- A National Audit Office-hosted Ministry regulatory framework for land registration and documentation describes the DLS Survey, Land Valuation and Cartography units; it says the Cartography Unit prepares large-scale maps, reviews existing maps and that the country is mapped topographically, while cadastral maps are available for specified areas: https://nao.gm/wp-content/uploads/2024/05/MoLRG_Land-Registration-and-Documentation.pdf — E1/E2 for the report's description, but the actual map products and current mandate need direct confirmation.
- The National Land Policy describes the Department of Physical Planning and Housing and local-government structures: https://molrg.gov.gm/wp-content/uploads/2025/03/National-Land-Policy.pdf — E1 for policy context, not a boundary data edition.

**What this supports:** DLS is a strong candidate technical custodian/contact for national geospatial and cartographic information. The UN listing supports the designation “National Geospatial Information Authority” as a discovery lead. The Cartography Unit appears relevant to official mapping.

**What this does not yet prove:** the current legal instrument defining DLS as national geospatial authority; whether it is the issuing authority for administrative boundary codes or merely the custodian/producer of maps; current authoritative polygon datasets, their coordinate reference systems, scale/accuracy, edition and effective date; and redistribution rights.

**Required follow-up evidence:** current Survey Act and relevant regulations; formal confirmation of the national geospatial authority designation and scope; current catalogue of official geospatial products; metadata, map series and boundary datasets; code and coordinate reference system documentation; publication/edition history; and written licence/reuse terms.

**Interim classification:** E1/E2 candidate technical geospatial authority/custodian; E3 external corroboration of national geospatial designation; E4 for any specific boundary edition. Not approved.

### GMB-GEO-004 — Ministry of Lands and Regional Government / Directorate of Local Government / Department of Physical Planning

**Potential domain:** local-government administrative arrangements, planning boundaries, local development and spatial planning.

**Evidence located:**
- Official government directory identifies the ministry and relevant departments: https://gambia.gov.gm/ministry-of-lands-and-regional-government/ — E1.
- National Land Policy describes the Department of Physical Planning and Housing's responsibilities for physical development plans, housing development, development control, planning permits and rural community planning: https://molrg.gov.gm/wp-content/uploads/2025/03/National-Land-Policy.pdf — E1.
- The Local Government Act provisions located assign particular boundary demarcation functions to the IEC on request of the responsible department, with Gazette publication and statutory approval requirements: https://extranet.who.int/cpcd/sites/default/files/public_file_repository/GMB_Gambia-The-Local-Government-Act_2002.pdf — E1/E2.

**What this supports:** the ministry and its departments are important policy, administrative and technical stakeholders; they should be consulted on local-government and planning geography.

**What this does not yet prove:** that the ministry or any listed directorate is itself the issuing authority for each LGA/district/ward boundary. Where the law assigns demarcation to IEC, the ministry's request/administrative role must not be confused with the IEC's boundary instrument.

**Required follow-up evidence:** written clarification of each department's role; current local-government schedules and Gazette instruments; district and ward lists; any approved planning-region or settlement scheme; and data licensing terms.

**Interim classification:** E1 institutional/policy stakeholder; not independently established as issuing authority for every geography type. Not approved.

### GMB-GEO-005 — United Nations Geospatial Information Section (SALB)

**Potential domain:** discovery and comparison of national administrative-boundary information.

**Evidence located:** Gambia's Second Administrative Level Boundaries page identifies DLS as the National Geospatial Information Authority but lists no historic table and no geospatial datasets: https://salb.un.org/en/data/gmb — E3.

**What this supports:** a useful international directory entry and a lead for confirming the national contact/authority.

**What this does not prove:** any current Gambia boundary edition, official national endorsement, geometry availability, licence, or completeness.

**Required follow-up evidence:** direct confirmation from DLS/UN SALB whether a national dataset has been submitted, reviewed, withheld, or is unavailable; source authority; dataset edition; boundary level; reference date; metadata; and licence.

**Interim classification:** E3 discovery source only. Not an issuing authority and not approved as a canonical Gambia geography system.

### GMB-GEO-006 — geoBoundaries / other open boundary aggregators

**Potential domain:** provisional visualization, data-quality comparison and discovery where the exact dataset is documented.

**Evidence located:** a secondary map publication describes a Gambia administrative map using geoBoundaries GMB ADM1, 2020, CC BY 4.0, and separately shows 2024 preliminary census population data: https://www.geo-ref.net/pdf/gambia.pdf — E3.

**What this supports:** a possible third-party boundary layer for technical comparison or a clearly labelled illustrative map after independent review.

**What this does not prove:** Gambian government endorsement; legal boundary status; alignment with the 2024 census geography; completeness of district/village levels; or that the aggregator's licence covers every upstream component without additional terms.

**Required follow-up evidence:** exact upstream geoBoundaries release and record ID; upstream source lineage; file checksum; geometry metadata; licence text and attribution requirements; known limitations; and direct comparison with the current IEC/DLS/GBoS official material.

**Interim classification:** E3 secondary data candidate only. Not approved for canonical mapping, official reporting, legal boundaries or automated geographic joins.

## 4. Critical distinction: geography families that must remain separate

The source review indicates at least these separate geography domains:

| Domain | Likely relevant source | Must not be assumed equivalent to |
|---|---|---|
| Local Government Areas | IEC statutory demarcation; ministry request/administration; GBoS statistical reporting | census enumeration areas, electoral constituencies |
| Districts | IEC Gazette orders under Local Government Act; ministry context | LGA, region, village or constituency |
| Wards | IEC legal/electoral orders | census areas or village boundaries |
| National Assembly constituencies | IEC legal boundary instruments | wards, districts or LGAs |
| Census/statistical geography | GBoS census geography and metadata | legal administrative boundaries unless explicitly documented |
| Settlements/villages | GBoS settlement directory; DLS/other official records; local authority confirmation | legal village polygons or administrative districts |
| Land parcels/cadastral units | DLS survey/cartography and land records | villages, wards or statistical areas |
| Physical planning areas | Department of Physical Planning and relevant plans | administrative or electoral boundaries |

A matching label does not establish the same geography. A settlement directory entry does not establish a polygon. A point coordinate does not establish that a location is legally inside a given ward or district without an approved boundary edition and spatial method.

## 5. Important temporal and naming risks

1. The 2024 census report and IEC's 2026 constituency statistics are distinct publications and must not be treated as one shared geography edition.
2. The census preliminary report uses LGA reporting and maps; this does not prove that it publishes a complete official administrative boundary dataset.
3. The Local Government Act text found is the 2002 Act copy hosted by WHO; the current consolidated law, amendments and Gazette schedules must be checked before legal reliance.
4. The UN SALB profile identifies DLS but currently offers no Gambia geospatial dataset; this is a gap, not proof that no national data exists.
5. Third-party administrative maps may use different names, codes, vintages and boundary sources. Their apparent fit to census totals is not legal or statistical validation.
6. Names such as Western/West Coast, Banjul/Greater Banjul, Janjanbureh/Central River, and local district spellings must be preserved as published in each source; do not silently normalize or collapse them.
7. The administrative structure described in different publications may vary by reference date and purpose. Every catalogue record must carry its own exact edition and source snapshot.

## 6. Source and edition evidence required before catalogue approval

For each candidate system/edition, collect:

- issuing authority's exact name and legal mandate;
- system family name, domain and intended use;
- exact edition/release identifier as published;
- original Gazette notice/order or official release;
- publication date and authority-effective date;
- geography levels, official codes, names and hierarchy;
- official data file(s), format, coordinate reference system, scale/resolution and accuracy;
- coverage and exclusions;
- metadata, lineage and method of boundary creation;
- correction, withdrawal and supersession notices;
- licence, copyright, attribution, redistribution and derivative-work conditions;
- download/access date and immutable source snapshot/checksum;
- independent verification and approval record.

If a required item cannot be established, retain the source as unapproved evidence and do not use it for canonical mapping.

## 7. Proposed next contact and verification sequence

This is a research sequence, not an instruction that any institution has been contacted:

1. **GBoS:** request the 2024 census geography technical documentation, settlement directory metadata, official LGA/district codes, GIS boundary availability, census geography edition and licence. Ask specifically whether census reporting areas are identical to current legal administrative units.
2. **IEC:** request the current Gazette instruments and boundary datasets for LGAs, districts, wards and constituencies; ask for legal effective dates, amendments, code lists and the authoritative status of current digital maps.
3. **DLS:** request written confirmation of its national geospatial authority role, official administrative-boundary custodianship, map catalogue, current boundary files, coordinate reference systems, lineage and reuse terms.
4. **Ministry / Directorate of Local Government / Department of Physical Planning:** clarify which offices request, administer, plan, approve or maintain each geography class; obtain current local-government schedules and planning geography metadata.
5. **UN SALB:** ask whether an official national dataset has been submitted or reviewed and whether DLS remains the designated national contact.
6. **Third-party aggregators:** retain only as comparison candidates after tracing each geometry to its upstream source and licence.

Record all replies as evidence with the respondent's institutional role, date, exact document title, URL/file reference, and any limits on publication or reuse. No reply should be inferred from a directory listing.

## 8. Provisional source disposition

| Candidate | Research disposition | Permitted interim use in this project |
|---|---|---|
| GBoS | Strong official statistical-source candidate; exact geography edition unverified | Cite its official reports and metadata as source evidence; do not import or canonically map boundaries |
| IEC | Strong legal/electoral boundary authority candidate; specific current instruments/files unverified | Cite mandate and dated publications; do not infer a boundary edition from statistics alone |
| DLS | Strong national geospatial technical authority/custodian candidate; precise authority and product scope need direct confirmation | Contact/discovery lead; no canonical geometry ingestion |
| Ministry / DoLG / DPPH | Official policy and administrative stakeholders; issuing role varies by geography domain | Clarify responsibilities; do not substitute for statutory boundary instruments |
| UN SALB | International discovery listing; no Gambia dataset shown | Reference lead only |
| geoBoundaries / aggregators | Secondary comparison candidate | Clearly labelled non-authoritative research comparison only, if later licensed and validated |

No candidate is assigned a canonical system code, catalogue ID, approved edition ID, approval status or effective interval.

## 9. Governance and schema implications

- GOV-05 remains OPEN. This catalogue does not approve any authority, system, edition, country scope or intended use.
- GOV-01 and GOV-02 remain prerequisites: no shared-catalogue owner or proposal/verification/approval workflow is established by this research.
- GOV-04 remains relevant: public accessibility is not proof of redistribution rights.
- Option B in the geography system/edition proposal remains an engineering recommendation only.
- The 17-table inventory remains unchanged. No new edition table is added.
- The current geography schema must not be frozen until the system-family/edition decision and authority evidence are approved.
- No crosswalk, equivalence, aggregation, boundary conversion or automatic mapping is authorised.
- Source-reported labels/codes remain preserved exactly; unresolved geography remains unmapped.
- No national boundary dataset is ingested into the shared catalogue by this document.

## 10. Future verification tests

Before any approved source/edition enters the shared catalogue, test:
1. The authority mandate covers the exact geography domain and intended use.
2. The authority and scheme identity are evidenced independently of the dataset vendor.
3. An official edition label and publication date are present.
4. Legal effective date is not inferred from publication or retrieval date.
5. Gazette boundary instruments and digital geometry are reconciled.
6. A dataset cannot be approved solely because it appears on a government website.
7. A third-party boundary file cannot be labelled official without source lineage and written confirmation.
8. The GBoS census LGA reporting geography is not assumed identical to an IEC legal boundary edition without evidence.
9. Electoral constituency, ward, district and LGA records cannot be interchanged.
10. Census statistical areas cannot be used as legal administrative areas by default.
11. A settlement-directory row cannot be treated as a village polygon.
12. A cadastral parcel cannot be treated as a settlement or administrative geography.
13. Code uniqueness is scoped to the approved system and exact edition.
14. Source names and codes are preserved exactly as published.
15. Different spellings or labels do not trigger automatic equivalence.
16. An edition correction preserves the previous source snapshot and observations.
17. Licence terms permit the intended storage, display, transformation and redistribution.
18. Missing licence evidence blocks public redistribution.
19. A withdrawn edition remains historically traceable without being selectable as current.
20. A new edition does not rewrite historical observations or comparison snapshots.
21. A VDC cannot write to shared authority/edition records.
22. A shared catalogue administrator cannot bypass actor provenance and audit controls.
23. Unmapped or ambiguous source geography remains unmapped rather than defaulting to the latest edition.
24. Crosswalks and geographic roll-ups remain disabled unless separately approved and tested.

These are proposed future tests, not tests claimed to have been implemented or passed.

## 11. Open evidence gaps

- Current consolidated Statistics Act 2005 and exact GBoS authority for statistical geography classifications.
- Current consolidated Local Government Act and all relevant amendments/schedules.
- Current Elections Act and official Gazette boundary orders for constituencies, wards, districts and LGAs.
- Official DLS mandate and written confirmation of its National Geospatial Information Authority role.
- Current official GIS boundary files, metadata, code lists and edition identifiers from each relevant institution.
- Whether the 2024 census preliminary report has been superseded by a final report and what geography metadata accompanies it.
- Licence/reuse terms for GBoS, IEC, DLS and third-party boundary products.
- Official settlement/village directory source, edition, identifiers and polygon/point semantics.
- Approved cross-border, customary and disputed-boundary handling rules, if relevant.

## 12. Readiness and explicit non-actions

**GOV-05 remains OPEN. No authority or geography edition is approved. Migration readiness remains NOT READY.**

This research catalogue does not:
- approve GBoS, IEC, DLS, the Ministry, UN SALB or geoBoundaries as a canonical authority/system;
- approve the 2024 census, 2026 electoral statistics or any boundary vintage as a canonical geography edition;
- establish a legal boundary for Torro Bah, Lower Baddib District or any other settlement;
- select Option A, B or C for the system-family/edition schema;
- change the 17-table inventory;
- create catalogue records or import GIS data;
- author or execute SQL or migrations;
- change databases, RLS, grants, roles, permissions, RPCs or triggers;
- enable geographic crosswalks, conversions, joins, roll-ups or imputation;
- change hosted Supabase, deploy, merge PR #14 or change its state.

**Result: EVIDENCE CATALOGUE DRAFTED — CANDIDATES IDENTIFIED — FORMAL VERIFICATION AND GOVERNANCE APPROVAL REQUIRED.**

## 13. Change log

- 5 December 2026: researched public institutional and legal evidence for Gambian geography sources; separated statistical, electoral, geospatial, local-government, planning and third-party domains; documented edition, mandate, legal-instrument, data and licensing gaps.
- No authority, dataset, edition or schema option approved; no database or application changes.
