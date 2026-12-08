# Research questionnaire catalogue — working draft

Prepared 8 December 2026. Source catalogue: `research-client/questionnaire-catalogue.mjs`.

The first structured questionnaire catalogue contains 20 topic templates:

1. Household Profile
2. Water Supply & Sanitation
3. Housing & Construction
4. Livelihoods & Occupations
5. Agriculture & Livestock
6. Education & Literacy
7. Health Service Access
8. Youth Skills & Employment
9. Women's Economic Participation
10. Community Infrastructure
11. Roads & Transport
12. Energy & Connectivity
13. Environment & Forestry
14. Waste Management
15. Food Security & Household Resilience
16. Local Businesses & Markets
17. Social Support & Inclusion
18. Community Representation & Cohesion
19. Community Participation & Governance
20. Development Priorities & Projects
21. Community Assets & Income-Generating Activities

The code catalogue currently has 21 topic entries because asset/enterprise research is kept separate from development priorities. The target of 20 should be reconciled before the catalogue is published as a VDC instrument; do not silently remove either topic.

## Adaptive interview behaviour

The Livelihoods & Occupations questionnaire includes a primary-occupation question. It selects relevant follow-up questions:

- Mason: type of construction work, training route, materials, tools, safety and local demand.
- Farmer: crops, land access, water access and inputs.
- Trader: goods/services, market access and storage.
- Teacher: education level and learning resources.
- Health worker: general service role and non-identifying resource gaps.
- Carpenter: products/services and tools/workspace.
- Student: skills interests and barriers to training or work.

The helper `getQuestionsForAnswers` returns the base questions plus the matching branch. It does not collect or store answers; the actual questionnaire version and routing rules must be published through the secured Research workflow.

## Ethical and privacy defaults

- All template questions are optional by default and permit respondents to skip.
- No default template requests a respondent's name, national identity number, phone number or exact date of birth.
- Health questions concern service access, not diagnoses or clinical histories.
- Social support questions concern general service gaps, not identifiable welfare cases.
- The community-representation template is disabled unless the VDC approves a specific research purpose and consent protocol. It contains optional self-description only; it does not assume or infer religion, ethnicity or other affiliation.
- Sensitive questions must be optional, carry a recorded reason, use separate purpose-specific consent and restricted access.
- Small-group representation must not be published where respondents could be identified. The current disclosure controls are provisional and require a VDC-approved policy before any public release.
- Each real study must have its own plain-language consent text, purpose, data-retention period, access plan and review/approval process. The catalogue's consent summary is not a substitute for that study-specific approval.

## Status and next steps

This is a structured template foundation, not an approved survey instrument and not an invitation to enter real community data. It needs content review by the VDC and field testing with synthetic data before publication. The questionnaire versioning workflow must preserve immutable published versions, and changes must create a new version rather than altering a form already used in interviews.
