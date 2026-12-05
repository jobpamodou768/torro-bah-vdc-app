# Interim reporting and record-completeness review

Review date: 2026-12-05
Branch: `interim/torro-bah-record-keeping-app`

## 1. Reporting objective

The interim app should eventually produce reliable VDC summaries from records already entered in the registers. A report must show its source scope, generation time and limitations. It must never invent missing figures or imply that a draft has been formally approved.

## 2. Aggregate report implemented in the preview

The Reports screen now generates a local aggregate register summary for these groups:

- Membership and officers: members, officer appointments, committees.
- Meetings and attendance: meetings, agenda items, attendance, minutes.
- Decisions and actions: resolutions, action items.
- Correspondence.
- Document register and document versions.
- Projects and activities: projects, milestones, activities, progress updates.
- Assets and property: assets, movements, maintenance.
- Visitors and stakeholders: visitor records, stakeholders, engagements.

For each register it displays the number of records and number whose internal record status is `draft`. It also displays the latest valid record update timestamp and total records counted. The report can be refreshed and sent to the browser's print dialog, where the user may choose a PDF printer if available.

The report uses only aggregate counts and timestamps. It does not render record names, personal contact details, correspondence summaries, document contents, visitor contact details, privacy-classification values or confidential narrative fields. It counts records in classified registers without displaying or applying classification labels; classification does not remove a record from aggregate totals. It excludes every finance register because finance remains locked in the preview.

## 3. Interpretation rules

- The count is limited to the current browser profile and device. It does not represent all VDC records across devices or officers.
- A record's internal `draft` status is not the same as a module-specific field such as meeting status, project status or minutes approvalStatus.
- A value entered in a field named approvalStatus is not evidence that an enforceable approval workflow occurred. The preview does not yet implement authenticated submit/review/approval controls.
- A generated report is not signed, approved, independently verified or an official VDC statement.
- Empty registers are reported as zero records; the report does not estimate missing data.
- Finance records are excluded, not treated as zero balances or zero transactions.

## 4. Record completeness — next design requirements

The present aggregate report measures register volume, not whether each record contains enough evidence for an official decision or report. A later completeness review should be register-specific and should distinguish:

1. **Required-field validity:** required fields passed schema validation when saved.
2. **Optional information gaps:** useful but unprovided details remain explicitly “not recorded”; they are not guessed.
3. **Relationship completeness:** where a record should link to a meeting, resolution, member, project or asset, the link should be checked. Some links are optional in the current schema, so missing links must not be presented as broken links.
4. **Evidence completeness:** a document or receipt may be required for a particular process, but file upload and evidence verification are not yet implemented.
5. **Workflow completeness:** draft, submitted, reviewed, approved, returned, completed and closed must be distinct lifecycle states only when the corresponding enforceable workflow exists.
6. **Time-period coverage:** reports must disclose their date range and whether undated records were excluded.
7. **Data quality:** duplicate references, invalid dates, orphaned links, contradictory dates and inconsistent statuses should be flagged rather than silently corrected.

## 5. Recommended future report set

After the underlying workflows and evidence controls are implemented and tested, build separate reports for:

- Membership and officer appointment history, with personal fields restricted.
- Meeting register, attendance and minutes approval history.
- Resolutions and overdue/open action items.
- Incoming/outgoing correspondence and follow-up, with confidentiality filtering.
- Project/activity progress and milestone exceptions.
- Document register and version history, respecting classification.
- Asset inventory, movement and maintenance.
- Visitor/stakeholder engagement summaries with contact information excluded by default.
- Financial cashbook, income/expenditure and approval/audit reports only after the approved separation-of-duties controls are enforced.

Each future report should support a clear period filter, generated-on timestamp, source-register scope, record-status breakdown, missing-data notes, confidentiality handling and a printable layout. Financial reports require separate access controls and must not be included in general reports.

## 6. Current limits and testing

This is source-level implementation of an aggregate local report. It has not yet been executed in a real browser. Print layout, browser print-to-PDF, mobile layout, empty-register handling and large-register performance still require browser testing. No real VDC data should be entered into the preview.

The report is not a replacement for an official signed minute, audited account, approved project report or VDC resolution.

## 7. Privacy boundary with encrypted backups

The aggregate report and encrypted backup have different purposes. The report exposes counts and update timestamps only. The encrypted backup is a full local-data archive: it preserves saved field values and classification labels across supported registers, as well as correction/evidence/version metadata, local audit events and app metadata. It is not filtered by privacy classification. The backup preview shows register counts and export date only, not personal or narrative field values. Encryption protects the exported file; live browser storage remains unencrypted. Finance registers must remain empty and are rejected if non-empty. Until authentication, access controls and live-data protection are complete, use synthetic test data only.
