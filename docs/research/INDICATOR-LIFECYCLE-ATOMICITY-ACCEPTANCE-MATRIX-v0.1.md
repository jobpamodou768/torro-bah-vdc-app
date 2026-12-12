# Research Indicator Lifecycle and Atomicity Acceptance Matrix v0.1

## Purpose

Record the lifecycle and atomicity controls already exercised by the disposable PostgreSQL 17 indicator-catalogue workflow. This matrix describes the tests in the current mainline port; it is not a production certification.

## Verified runtime coverage

The catalogue workflow runtime test exercises:

- A submitted version cannot be revised before a reviewer decides it.
- Rejection without a meaningful written reason is denied.
- A rejected operation leaves the submitted version unchanged and does not append a misleading rejection event.
- A new revision preserves lineage, starts as a draft, and does not silently copy source bindings.
- A successfully reviewed revision can be approved and audited.
- An indicator family cannot be retired while another approved version remains active.
- Retirement of the final approved version records the family retirement.
- An auditor without the required review authority cannot retire an indicator.
- Rejected revision attempts do not leave extra version records.
- Existing successful authoring, binding, submission, review, revision and retirement paths remain covered.

## Atomicity interpretation

The test checks both lifecycle rows and associated history after expected failures. A denied operation must not partially change the indicator state or create an event suggesting that an action succeeded.

## Scope and limits

- Synthetic records and roles in disposable PostgreSQL 17 CI only.
- The test does not authorize hosted migration or production use.
- No respondent-response collection, real-data fieldwork, offline response sync, cross-VDC aggregation or publication activation is enabled by this matrix.
- Passing these checks does not replace independent security review, hosted schema reconciliation, end-to-end acceptance or governance authorization.
