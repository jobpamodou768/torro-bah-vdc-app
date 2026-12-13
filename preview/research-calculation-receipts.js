(function () {
  "use strict";
  if (window.__researchCalculationReceiptWorkspaceLoaded) return;
  window.__researchCalculationReceiptWorkspaceLoaded = true;

  const previousInitialize = window.initializeResearchModule;
  if (typeof previousInitialize !== "function") return;

  const READ_PERMISSIONS = new Set([
    "manage_research_indicators",
    "review_research_indicators",
    "audit_research_history"
  ]);

  function make(tag, text, className) {
    const node = document.createElement(tag);
    if (text !== undefined && text !== null) node.textContent = String(text);
    if (className) node.className = className;
    return node;
  }

  function message(node, value, state) {
    node.textContent = value;
    node.dataset.state = state || "info";
  }

  function addReceiptDetails(parent, heading, result, key) {
    const section = make("section", undefined, "research-overview-card");
    section.append(make("h4", heading));
    const value = result && result[key] ? result[key] : null;
    if (!value) {
      section.append(make("p", "No saved receipt is available for this draft.", "hint"));
    } else {
      const status = key === "receipt"
        ? value.verificationStatus + " · publication eligible: " + String(value.publicationEligible)
        : value.evidenceReviewStatus + " · respondent provenance: " + value.respondentProvenanceStatus;
      section.append(make("p", status, "research-study-meta"));
      const digest = result.receiptHash || result.reviewHash || value.evidenceDigest || "";
      if (digest) section.append(make("small", "Integrity hash: " + digest));
      if (value.reviewScope) section.append(make("p", value.reviewScope, "hint"));
      const details = make("details");
      details.append(make("summary", "View complete saved record"));
      const pre = make("pre", JSON.stringify(value, null, 2), "research-receipt-json");
      details.append(pre);
      section.append(details);
    }
    parent.append(section);
  }

  function renderDrafts(list, drafts, client, vdcId, signal) {
    list.replaceChildren();
    if (!Array.isArray(drafts) || drafts.length === 0) {
      list.append(make("p", "No aggregate calculation drafts have been saved for this VDC.", "hint"));
      return;
    }

    for (const draft of drafts) {
      const payload = draft.payload || {};
      const calculation = payload.calculationReceipt || {};
      const card = make("article", undefined, "research-study-card");
      card.append(
        make("h4", "Calculation draft · sequence " + draft.sequence),
        make("p", "Saved: " + (draft.createdAt || payload.recordedAt || "date unavailable"), "research-study-meta"),
        make("p", "Indicator: " + (calculation.indicatorId || payload.indicatorId || "not recorded")),
        make("p", "Result: " + (calculation.value === undefined ? "not available" : calculation.value)
          + " · status: " + (draft.status || payload.status || "unknown")),
        make("p", "Quality status: " + (payload.qualityStatus || "not verified")
          + " · publication eligible: " + String(payload.publicationEligible === true))
      );
      card.append(make("small", "Draft hash: " + (draft.entryHash || "unavailable")));
      const actions = make("div", undefined, "button-row");
      const qualityButton = make("button", "View quality receipt", "secondary");
      qualityButton.type = "button";
      const evidenceButton = make("button", "View source-evidence review", "secondary");
      evidenceButton.type = "button";
      const output = make("div", undefined, "research-receipt-results");
      qualityButton.addEventListener("click", async () => {
        qualityButton.disabled = true;
        message(output, "Checking saved quality receipt...", "info");
        try {
          const { data, error } = await client.rpc("research_get_calculation_draft_quality", {
            p_vdc_id: vdcId,
            p_draft_id: draft.id
          });
          if (signal.aborted) return;
          output.replaceChildren();
          if (error) {
            message(output, "Quality receipt could not be read. Check permissions and migration status.", "error");
          } else {
            message(output, data ? "Saved quality assessment receipt loaded." : "No quality assessment receipt has been saved.", data ? "success" : "warning");
            if (data) addReceiptDetails(output, "Quality assessment receipt", data, "receipt");
          }
        } catch {
          if (!signal.aborted) message(output, "The quality receipt request failed. Check the connection and retry.", "error");
        } finally {
          if (!signal.aborted) qualityButton.disabled = false;
        }
      }, { signal });

      evidenceButton.addEventListener("click", async () => {
        evidenceButton.disabled = true;
        message(output, "Checking saved source-evidence review...", "info");
        try {
          const { data, error } = await client.rpc("research_get_calculation_draft_source_evidence_review", {
            p_vdc_id: vdcId,
            p_draft_id: draft.id
          });
          if (signal.aborted) return;
          output.replaceChildren();
          if (error) {
            message(output, "Source-evidence review could not be read. Check permissions and migration status.", "error");
          } else {
            message(output, data ? "Saved source-evidence review loaded." : "No source-evidence review has been saved.", data ? "success" : "warning");
            if (data) addReceiptDetails(output, "Source-evidence review", data, "review");
          }
        } catch {
          if (!signal.aborted) message(output, "The source-evidence review request failed. Check the connection and retry.", "error");
        } finally {
          if (!signal.aborted) evidenceButton.disabled = false;
        }
      }, { signal });

      actions.append(qualityButton, evidenceButton);
      card.append(actions, output);
      list.append(card);
    }
  }

  let activeController = null;
  async function initialise(context) {
    activeController?.abort();
    const controller = new AbortController();
    activeController = controller;
    const { supabaseClient: client, vdcId, user } = context || {};
    const research = document.getElementById("research");
    const nav = research?.querySelector(".research-subnav");
    const existingTab = nav?.querySelector("#researchCalculationReceiptsTab");
    const existingWorkspace = research?.querySelector("#researchCalculationReceiptsWorkspace");
    if (existingTab) existingTab.hidden = true;
    if (existingWorkspace) {
      existingWorkspace.hidden = true;
      existingWorkspace.querySelector("#researchCalculationDraftList")?.replaceChildren();
      const oldStatus = existingWorkspace.querySelector("#researchCalculationReceiptsStatus");
      if (oldStatus) message(oldStatus, "Checking the current Research session...", "info");
    }
    if (!client || !vdcId || !user?.id || !nav) return;

    let permissions;
    try {
      const result = await client.rpc("get_my_vdc_permissions", { target_vdc_id: vdcId });
      if (controller.signal.aborted) return;
      if (result.error || !Array.isArray(result.data)) return;
      permissions = new Set(result.data.map(row => row.permission_code).filter(Boolean));
    } catch {
      return;
    }
    if (![...READ_PERMISSIONS].some(permission => permissions.has(permission))) return;

    let tab = nav.querySelector("#researchCalculationReceiptsTab");
    if (!tab) {
      tab = make("button", "Calculation receipts");
      tab.id = "researchCalculationReceiptsTab";
      tab.type = "button";
      tab.addEventListener("click", () => {
        nav.querySelectorAll("button").forEach(button => {
          button.classList.toggle("active", button === tab);
          if (button !== tab && button.hasAttribute("aria-selected")) button.setAttribute("aria-selected", "false");
        });
        research.querySelectorAll("[data-research-panel]").forEach(panel => { panel.hidden = true; });
        research.querySelectorAll(".research-receipt-workspace").forEach(panel => { panel.hidden = true; });
        workspace.hidden = false;
        tab.setAttribute("aria-selected", "true");
      });
      nav.append(tab);
    }
    tab.hidden = false;
    let workspace = research.querySelector("#researchCalculationReceiptsWorkspace");
    if (!workspace) {
      workspace = make("section", undefined, "research-page research-receipt-workspace");
      workspace.id = "researchCalculationReceiptsWorkspace";
      workspace.hidden = true;
      workspace.append(
        make("h3", "Aggregate calculation receipts"),
        make("p", "Read-only review of saved calculation drafts, independent quality assessments and source-evidence review records. These records concern manually entered aggregates; they do not verify respondent provenance or authorise publication.", "hint")
      );
      const status = make("div", "Checking calculation-draft access...", "research-module-status");
      status.id = "researchCalculationReceiptsStatus";
      status.setAttribute("role", "status");
      const list = make("div", undefined, "research-study-list");
      list.id = "researchCalculationDraftList";
      workspace.append(status, list);
      const indicators = research.querySelector('[data-research-panel="indicators"]');
      if (indicators?.parentNode) indicators.parentNode.insertBefore(workspace, indicators.nextSibling);
      else research.append(workspace);
    }

    if (nav.dataset.receiptWorkspaceNavigationBound !== "true") {
      nav.dataset.receiptWorkspaceNavigationBound = "true";
      nav.addEventListener("click", event => {
        const clicked = event.target instanceof Element ? event.target.closest("button") : null;
        if (clicked && clicked.id !== "researchCalculationReceiptsTab") {
          const receiptWorkspace = research.querySelector("#researchCalculationReceiptsWorkspace");
          if (receiptWorkspace) receiptWorkspace.hidden = true;
        }
      });
    }

    const status = workspace.querySelector("#researchCalculationReceiptsStatus");
    const list = workspace.querySelector("#researchCalculationDraftList");
    message(status, "Loading VDC calculation drafts...", "info");
    try {
      const { data, error } = await client.rpc("research_list_calculation_drafts", {
        p_vdc_id: vdcId,
        p_limit: 50
      });
      if (controller.signal.aborted) return;
      if (error) {
        list.replaceChildren();
        message(status, "Calculation drafts are unavailable. Confirm the database migrations and this account's VDC permissions.", "error");
        return;
      }
      renderDrafts(list, data, client, vdcId, controller.signal);
      message(status, "Loaded " + (Array.isArray(data) ? data.length : 0)
        + " calculation draft(s). Receipt details are retrieved from permission-checked backend functions.", "success");
    } catch {
      if (!controller.signal.aborted) message(status, "The calculation-draft register could not be reached. Check the connection and retry.", "error");
    }
  }

  window.initializeResearchModule = async function(context = {}) {
    await previousInitialize(context);
    await initialise(context);
  };
})();