# Research conditional logic and sensitive-data security

Status: implementation design and acceptance criteria. This is not a deployed feature or a production migration.

## 1. Interview routing model

The 20 approved questionnaire categories remain the canonical catalogue. Adaptive routing changes which questions are shown; it does not silently remove a category or change its approved wording.

At the start of an interview, the enumerator records respondent type and one or more roles/circumstances. Role selection supports multiple values. A respondent may be, for example, a mason and farmer. The routing engine evaluates each role and the current answers; it must not assume that one occupation is the person's only role.

Question rules are version-bound. A published questionnaire version and its question tree are immutable. A change to wording, validation, branching or options creates a new version.

## 2. Rule semantics

Supported rule types:

- `show`: show the target when the source condition matches.
- `hide`: hide the target when the source condition matches.
- `require`: mark the target required when the source condition matches.
- `follow_up`: show a follow-up question when the source condition matches.
- `skip_to`: set the next navigation target when the source condition matches; it does not erase answers.

Supported operators:

- `equals`, `not_equals`
- `contains`, `not_contains`
- `greater_than`, `less_than`
- `answered`, `not_answered`

Evaluation is deterministic and server-authoritative:

1. Load only rules belonging to the interview's pinned questionnaire version.
2. Evaluate source answers using typed JSON values; do not coerce arbitrary strings into numbers.
3. If a target has one or more active `show`/`follow_up` rules, it is visible when at least one matches.
4. A matching `hide` rule takes precedence over visibility.
5. A matching `require` rule makes a visible target required.
6. `skip_to` affects navigation only; hidden answers remain retained in revision history and are excluded from applicable calculations unless explicitly defined.
7. Unanswered source questions do not match answer-dependent operators. The `answered` and `not_answered` operators are evaluated from response status.
8. Conflicting rules, invalid types, missing targets, references across versions, or cycles block questionnaire publication.

The client may evaluate rules for a fast offline display, but the server re-evaluates them before submission and verification. Client evaluation is never an authority for requiredness, eligibility or statistics.

## 3. Publication-time rule validation

Before a questionnaire version can be published, validation must confirm:

- Every source and target belongs to the same questionnaire version.
- Rule operators are compatible with the source question's response type.
- Comparison values are valid for the selected operator and response type.
- No question routes to itself.
- The directed question-routing graph contains no cycles.
- Every `skip_to` target is a valid later navigation point under the version's defined ordering.
- Required questions have a permitted response path, including an explicit prefer-not-to-answer option where appropriate.
- No rule makes a question both unconditionally hidden and unconditionally required.
- Role/circumstance routing supports multiple roles without duplicate questions or contradictory instructions.

The validation result must list errors by question code and rule ID. A version with any blocking error cannot be published.

## 4. Submission completeness

Submission must use the server-side visibility and requiredness evaluator. It must not demand answers to questions that are hidden by the active branch. It must require every visible required question to have a permitted answer status.

Permitted statuses are `answered`, `not_applicable`, `dont_know`, and `prefer_not_to_answer`. `skipped` is not accepted as a substitute for a required answer unless the server evaluator confirms that the question is not applicable/visible under the active route.

The RPC draft now contains a server-side rule evaluator, a question-state endpoint, and a structural validator that reports type mismatches, sensitive-source/required rules, invalid skip destinations, duplicate skip targets and routing cycles. The submit RPC uses the evaluator for required-question completeness. These functions remain unexecuted drafts and have not been tested against a live PostgreSQL instance. Publication must be wired to the validator before a questionnaire version can be published.

## 5. Sensitive questions

Sensitive questions are opt-in, never required by default, and must include a plain-language reason and purpose. A respondent can decline without losing access to the rest of the interview.

Sensitive answers and respondent identity are stored separately from ordinary responses. The database draft stores only client-side encrypted ciphertext, algorithm metadata and key version; it does not store plaintext answers, names, contact details or precise identity fields. The proposed AES-256-GCM payload format must include a fresh unique nonce and authentication tag with every encrypted value. Nonce reuse with the same key is prohibited.

The encryption key must not be stored in the research tables, localStorage, URLs, analytics, logs or error messages. A key-management and recovery design must be approved before collecting any sensitive answer. If a device cannot safely obtain and retain the necessary key, sensitive questions must be unavailable on that device.

Restricted reads of sensitive answers and respondent identity require the `view_restricted_research` permission and a non-empty purpose. The RPC draft returns ciphertext only and creates an immutable access event in the same transaction. Ordinary enumerators cannot read restricted answers merely because they collected the interview. The draft storage RPC requires explicit per-answer consent and accepts only encrypted payloads; a production key-management and recovery design is still outstanding.



## 6. Consent withdrawal and identity retention lifecycle

The SQL draft now provides three explicit lifecycle RPCs:

- `research_withdraw_respondent_consent`: requires a non-empty reason and either the identity creator or a VDC research manager. It marks consent withdrawn, clears identity ciphertext and key metadata, unlinks interviews, marks linked interviews withdrawn and clears their respondent roles and consent snapshot, deletes linked ordinary and sensitive raw answers plus response-batch payload metadata, and writes immutable review/access events. Repeated withdrawal returns an already-withdrawn result without recreating data.
- `research_schedule_respondent_retention`: requires `manage_research` and an explicit review date that is not in the past. No default retention period is invented by the software.
- `research_anonymise_expired_respondent`: requires `manage_research`, a due scheduled review date and a reason. It erases respondent identity and linked ordinary/sensitive answer payloads plus response-batch records, marks linked interviews withdrawn, clears role/consent snapshots, severs identity links, rotates internal respondent/client identity keys, and records immutable audit events.

The anonymisation RPC performs conservative identity-and-response erasure; it is not a substitute for a VDC-approved retention schedule. The private respondent record also pins consent to the exact text and published questionnaire version; identity creation is rejected if the supplied wording differs from that version. Withdrawal and anonymisation clear the stored consent wording and version link. It does not automatically decide legal holds, retention periods, or whether a study's remaining ordinary responses may continue to be used. Those rules must be approved before field use. Previously published aggregate reports cannot be recalled by this database operation; any withdrawal notice or correction to published outputs requires a separate governance process. A successful synthetic PostgreSQL test does not prove key destruction from device backups, exports, backups or other copies.

## 7. Offline and synchronisation safeguards

- Ordinary interview drafts may be stored in encrypted IndexedDB only after the device key lifecycle is implemented.
- Sensitive answers and respondent identity must never be written to plaintext localStorage or unencrypted IndexedDB.
- Ordinary response batches require unique client batch IDs and use a server idempotency ledger in the current RPC draft.
- A repeated batch ID from the same actor returns the original result; reuse by another actor or with a different expected revision is rejected.
- Every write pins the questionnaire version and expected interview revision.
- A stale revision is a conflict, not an automatic overwrite. The user must review the conflicting changes.
- Sync must not change the respondent's consent or questionnaire version.
- Device logout, account revocation and key rotation must invalidate local access according to the approved key lifecycle.

## 8. Required automated security and behaviour tests

| Area | Required test |
|---|---|
| Tenant isolation | A user in VDC A cannot read, write, link or infer a record in VDC B |
| Permission checks | Every RPC rejects a user lacking its specific permission |
| Assignment | A revoked, paused, expired or unrelated assignment cannot collect or submit |
| Consent | Missing general consent or sensitive-answer opt-in blocks the relevant action |
| Conditional routing | Hidden questions are not required; visible required questions are required |
| Rule safety | Invalid operators, type mismatches and routing cycles block publication |
| Version pinning | An interview cannot change its questionnaire version mid-session |
| Immutability | Published questions, options, rules and version metadata cannot be edited |
| Sensitive data | No plaintext is persisted; no ordinary response query returns sensitive data |
| Restricted access | Missing purpose or permission blocks reads; successful reads are audited |
| Separation of duties | Enumerator cannot review/verify own interview; reviewer cannot verify same interview |
| Offline retry | Same batch ID and actor returns original result without a second revision increment |
| Conflict handling | A different batch with a stale revision is rejected without overwriting |
| Audit integrity | Lifecycle and access events cannot be updated or deleted by authenticated users |
| Disclosure | Small-cell suppression and denominator/methodology checks block unsafe publication |

## 9. Release gates

This design is not ready for real community data until the evaluator and publication gates are executed and tested, the key-management workflow and retention/withdrawal controls are complete, aggregate statistics are calculated from verified responses, the encrypted offline client is integrated, and two-VDC adversarial tests pass. No role permission should be assigned without the VDC's separate approval.


The aggregate snapshot schema currently uses a **provisional minimum-cell floor of five**. A VDC may set a higher threshold through an approved disclosure policy; the draft does not permit lowering it below five. This is a technical privacy default, not an adopted Torro Bah VDC resolution.
