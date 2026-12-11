(function () {
  "use strict";

  const byId = id => document.getElementById(id);
  let activeContext = null;
  let activeDevices = new Map();
  let activeScopeKey = null;
  let initializationSequence = 0;

  function isCurrentDeviceContext(context, device) {
    // Device registration IDs are globally unique and bound to one user/VDC.
    // Account changes clear the selector before loading the next user's devices.
    const selected = byId("researchOfflineDevice")?.value;
    const result = Boolean(context && device && selected === device.id);
    window.__researchOfflineDebug = {
      contextUser: context?.user?.id || null,
      activeUser: activeContext?.user?.id || null,
      selectedDevice: selected || null,
      targetDevice: device?.id || null,
      result,
    };
    return result;
  }

  function message(value, state = "info") {
    const node = byId("researchOfflineMessage");
    if (!node) return;
    node.textContent = value;
    node.dataset.state = state;
  }

  function addText(parent, tag, value, className) {
    const node = document.createElement(tag);
    node.textContent = value;
    if (className) node.className = className;
    parent.append(node);
    return node;
  }

  function conflictExplanation(code) {
    const explanations = {
      SYNC_REVISION_CONFLICT: "The interview changed on the server after this batch was prepared. A reviewer must compare the current approved record with this preserved batch.",
      SYNC_CHALLENGE_INVALID: "The one-time server challenge is no longer valid. A reviewer must check the device and sync session before any further action.",
      SYNC_BATCH_ID_PAYLOAD_CONFLICT: "The same batch identifier is associated with different content. This requires security review; neither version may be silently overwritten.",
      INTERVIEW_REVISION_OR_SCOPE_CONFLICT: "The interview revision or authorised scope no longer matches this batch. A reviewer must check the assignment and interview scope.",
      SYNC_RESPONSE_VALIDATION_FAILED: "The server rejected the response structure or validation rules. The approved instrument and batch must be reviewed.",
    };
    return explanations[code] || "The server or queue reported a conflict that requires an authorised reviewer. Keep this encrypted batch unchanged until the cause is established.";
  }

  function identityFor(device, context) {
    return {
      user_id: context.user.id,
      vdc_id: context.vdcId,
      study_id: device.study_id,
      assignment_id: device.assignment_id,
      device_id: device.id,
      key_version: device.key_version,
    };
  }

  async function loadActiveDevices(context) {
    const { data, error } = await context.supabaseClient
      .from("research_device_registrations")
      .select("id,user_id,vdc_id,study_id,assignment_id,device_label,platform,key_version,status,approved_at")
      .eq("vdc_id", context.vdcId)
      .eq("user_id", context.user.id)
      .eq("status", "active")
      .order("approved_at", { ascending: false });
    if (error) throw new Error("APPROVED_DEVICE_LIST_UNAVAILABLE");
    return Array.isArray(data) ? data.filter(device =>
      device.user_id === context.user.id && device.vdc_id === context.vdcId
      && device.status === "active" && Number.isSafeInteger(device.key_version)
      && device.key_version > 0
    ) : [];
  }

  async function loadQueueModule() {
    const script = document.querySelector('script[src*="research-offline-workspace"]');
    if (!script?.src) throw new Error("OFFLINE_WORKSPACE_SCRIPT_URL_UNAVAILABLE");
    return import(new URL("./research-offline-queue.mjs", script.src).href);
  }

  async function loadSyncModule() {
    const script = document.querySelector('script[src*="research-offline-workspace"]');
    if (!script?.src) throw new Error("OFFLINE_WORKSPACE_SCRIPT_URL_UNAVAILABLE");
    return import(new URL("./research-device-sync.mjs", script.src).href);
  }

  function renderQueue(items, identity, list) {
    list.replaceChildren();
    const summary = byId("researchOfflineQueueSummary");
    const counts = { queued: 0, sending: 0, retryable_failure: 0, conflict: 0, accepted: 0 };
    for (const item of items) {
      if (Object.hasOwn(counts, item.status)) counts[item.status] += 1;
    }
    summary.textContent = items.length
      ? items.length + " encrypted item(s): " + counts.queued + " queued, "
        + counts.sending + " sending, " + counts.retryable_failure + " retryable, "
        + counts.conflict + " conflict(s)."
      : "No encrypted response batches are waiting on this device.";
    if (!items.length) {
      addText(list, "p", "The local queue is empty.", "hint");
      return;
    }
    for (const item of items) {
      const card = document.createElement("article");
      card.className = "research-offline-queue-item";
      addText(card, "h5", "Batch " + item.queue_item_id);
      addText(card, "p", "Status: " + item.status.replaceAll("_", " ")
        + " · Attempts: " + item.attempt_count, "hint");
      addText(card, "p", "Created: " + new Date(item.created_at).toLocaleString(), "hint");
      if (item.last_error_code) addText(card, "p",
        "Last result: " + item.last_error_code, "hint");
      if (item.status === "conflict") {
        addText(card, "p", "Review reason: " + conflictExplanation(item.last_error_code),
          "research-locked-note");
        addText(card, "p",
          "This batch is locked against automatic retry. Keep the encrypted original unchanged; an authorised reviewer must investigate it through the approved review process. This screen does not resolve, edit, merge or delete the batch.",
          "research-locked-note");
      } else if (["queued", "retryable_failure", "sending", "accepted"].includes(item.status)) {
        const retry = document.createElement("button");
        retry.type = "button";
        retry.className = "primary";
        retry.textContent = item.status === "sending" || item.status === "accepted"
          ? "Recover server receipt" : "Synchronise this batch";
        retry.dataset.syncBatch = item.queue_item_id;
        card.append(retry);
        if (item.status === "sending" || item.status === "accepted") {
          addText(card, "p",
            "A previous attempt may have reached the server. Recovery checks the durable receipt before any resend.",
            "hint");
        }
      }
      list.append(card);
    }
  }

  function normalizeDigest(value) {
    return String(value ?? "").replace(/^\\x/, "").toLowerCase();
  }

  function renderReceipts(rows, device, list) {
    window.__researchOfflineRenderCount = (window.__researchOfflineRenderCount || 0) + 1;
    list.replaceChildren();
    if (!rows.length) {
      addText(list, "p", "No server receipts are recorded for this device yet.", "hint");
      window.__researchOfflineRenderDebug = {
        rowCount: 0, listId: list.id, listTag: list.tagName, htmlAfterRender: list.innerHTML,
      };
      return;
    }
    for (const row of rows) {
      const receipt = row.receipt_data;
      const valid = receipt && receipt.receipt_version === 1
        && receipt.status === "accepted"
        && typeof receipt.challenge_id === "string" && receipt.challenge_id.length > 0
        && Number.isSafeInteger(receipt.previous_revision)
        && receipt.previous_revision + 1 === receipt.new_revision
        && receipt.batch_id === row.batch_id
        && receipt.device_id === device.id
        && receipt.interview_id === row.interview_id
        && receipt.saved_count === row.saved_count
        && receipt.new_revision === row.new_revision
        && normalizeDigest(receipt.payload_sha256) === normalizeDigest(row.payload_sha256);
      const card = document.createElement("article");
      card.className = "research-offline-receipt";
      addText(card, "h5", valid ? "Accepted batch " + row.batch_id : "Receipt requires review");
      addText(card, "p", valid
        ? "Server accepted " + receipt.saved_count + " response(s); interview revision "
          + receipt.previous_revision + " → " + receipt.new_revision + "."
        : "Receipt fields do not match the immutable server batch record. Do not treat this as a confirmed receipt.",
      valid ? "hint" : "research-locked-note");
      addText(card, "p", "Recorded: " + new Date(row.accepted_at).toLocaleString(), "hint");
      list.append(card);
    }
    window.__researchOfflineRenderDebug = {
      rowCount: rows.length, listId: list.id, listTag: list.tagName, htmlAfterRender: list.innerHTML,
    };
  }

  async function refreshReceipts(context, device) {
    const list = byId("researchOfflineReceiptList");
    const { data, error } = await context.supabaseClient
      .from("research_device_sync_batches")
      .select("batch_id,interview_id,saved_count,new_revision,payload_sha256,receipt_data,accepted_at")
      .eq("device_registration_id", device.id)
      .eq("user_id", context.user.id)
      .order("accepted_at", { ascending: false })
      .limit(10);
    if (error) throw new Error("SERVER_RECEIPT_HISTORY_UNAVAILABLE");
    if (!isCurrentDeviceContext(context, device)) return;
    renderReceipts(Array.isArray(data) ? data : [], device, list);
  }

  async function refreshSelectedDevice(contextOverride = null, deviceOverride = null) {
    const context = contextOverride || activeContext;
    const select = byId("researchOfflineDevice");
    const device = deviceOverride || activeDevices.get(select?.value);
    const queueList = byId("researchOfflineQueueList");
    const receiptList = byId("researchOfflineReceiptList");
    if (!context || !device) {
      byId("researchOfflineQueueSummary").textContent = "Select an approved active device to inspect its encrypted queue.";
      queueList.replaceChildren();
      receiptList.replaceChildren();
      addText(queueList, "p", "Select an approved active device to inspect its local queue.", "hint");
      addText(receiptList, "p", "No server receipts can be shown until an approved active device is selected.", "hint");
      return;
    }
    queueList.replaceChildren();
    receiptList.replaceChildren();
    byId("researchOfflineQueueSummary").textContent = "Loading encrypted queue metadata...";
    try {
      message("Reading encrypted queue metadata and server receipts...");
      const identity = identityFor(device, context);
      const queue = await loadQueueModule();
      const sync = await loadSyncModule();
      const retirementResults = await sync.retryPendingResearchDeviceKeyRetirements({
        client: context.supabaseClient,
        identity,
      });
      const items = await queue.listResearchOfflineQueue({ identity });
      if (!isCurrentDeviceContext(context, device)) return;
      renderQueue(items, identity, queueList);
      await refreshReceipts(context, device);
      if (isCurrentDeviceContext(context, device)) {
        const retirementPending = retirementResults.some((result) => result.status === "pending");
        message(retirementPending
          ? "Accepted records are preserved. Old-key retirement is waiting for complete server reconciliation; no source records or keys were deleted."
          : "Queue metadata and server receipt history loaded. Response contents remain encrypted and are not displayed.");
      }
    } catch (error) {
      if (activeContext?.user?.id === context?.user?.id
        && activeContext?.vdcId === context?.vdcId) {
        message(error instanceof Error ? error.message : "OFFLINE_QUEUE_UNAVAILABLE", "error");
      }
    }
  }

  async function retryBatch(batchId, button) {
    const context = activeContext;
    const device = activeDevices.get(byId("researchOfflineDevice")?.value);
    const permissions = context?.permissions instanceof Set
      ? context.permissions : new Set(context?.permissions || []);
    if (!context || !device || !permissions.has("collect_research")) return;
    button.disabled = true;
    try {
      message("Checking for a previous server receipt before retrying...");
      const sync = await loadSyncModule();
      const receipt = await sync.syncResearchOfflineQueueItem({
        client: context.supabaseClient,
        identity: identityFor(device, context),
        queue_item_id: batchId,
      });
      const queue = await loadQueueModule();
      const remainingItems = await queue.listResearchOfflineQueue({
        identity: identityFor(device, context),
      });
      if (isCurrentDeviceContext(context, device)) {
        renderQueue(remainingItems, identityFor(device, context), byId("researchOfflineQueueList"));
        renderReceipts([{
          batch_id: receipt.batch_id,
          interview_id: receipt.interview_id,
          saved_count: receipt.saved_count,
          new_revision: receipt.new_revision,
          payload_sha256: String.fromCharCode(92) + "x" + receipt.payload_sha256,
          receipt_data: receipt,
          accepted_at: receipt.accepted_at,
        }], device, byId("researchOfflineReceiptList"));
      }
      message("Server receipt confirmed: " + receipt.saved_count
        + " response(s) accepted at revision " + receipt.new_revision + "."
        + (receipt.key_retirement_status === "pending"
          ? " Accepted migration records are retained while old-key retirement awaits full reconciliation."
          : ""), "success");
    } catch (error) {
      await refreshSelectedDevice(context, device);
      message(error instanceof Error
        ? "Synchronisation did not complete: " + error.message
        : "Synchronisation did not complete. Check the connection and retry.", "error");
    } finally {
      button.disabled = false;
    }
  }

  window.initializeResearchOfflineWorkspace = async function (context) {
    const workspace = byId("researchOfflineWorkspace");
    const select = byId("researchOfflineDevice");
    const queueList = byId("researchOfflineQueueList");
    if (!workspace || !select || !queueList) return;
    const sequence = ++initializationSequence;
    const scopeKey = context?.user?.id && context?.vdcId
      ? context.user.id + ":" + context.vdcId : null;
    const previousScopeKey = activeScopeKey;
    const sameScope = Boolean(scopeKey && scopeKey === activeScopeKey);
    activeContext = context;
    window.__researchOfflineInitDebug = {
      sequence, scopeKey, previousScopeKey, sameScope,
      userId: context?.user?.id || null,
      vdcId: context?.vdcId || null,
      permission: Boolean(context?.permissions?.has?.("collect_research")),
    };
    if (!sameScope) {
      activeScopeKey = scopeKey;
      activeDevices = new Map();
      select.replaceChildren();
      select.disabled = true;
      queueList.replaceChildren();
      byId("researchOfflineReceiptList").replaceChildren();
      byId("researchOfflineQueueSummary").textContent = "Queue status will appear here.";
    }
    const permissions = context?.permissions instanceof Set
      ? context.permissions : new Set(context?.permissions || []);
    const allowed = Boolean(context?.supabaseClient && context?.user?.id
      && context?.vdcId && permissions.has("collect_research"));
    workspace.hidden = !allowed;
    if (!allowed) {
      window.__researchOfflineInitDebug.allowed = false;
      activeScopeKey = null;
      activeDevices = new Map();
      select.replaceChildren();
      select.disabled = true;
      queueList.replaceChildren();
      byId("researchOfflineReceiptList").replaceChildren();
      message("Offline queue access requires the explicit VDC collection permission.", "warning");
      return;
    }
    window.__researchOfflineInitDebug.allowed = true;
    try {
      const devices = await loadActiveDevices(context);
      if (sequence !== initializationSequence) return;
      const previousDeviceId = sameScope ? select.value : "";
      activeDevices = new Map(devices.map(device => [device.id, device]));
      select.replaceChildren();
      const placeholder = document.createElement("option");
      placeholder.value = "";
      placeholder.textContent = devices.length ? "Select an approved device" : "No approved active device";
      select.append(placeholder);
      for (const device of devices) {
        const option = document.createElement("option");
        option.value = device.id;
        option.textContent = device.device_label + " · " + device.platform;
        select.append(option);
      }
      const selectedDeviceId = activeDevices.has(previousDeviceId)
        ? previousDeviceId : (devices[0]?.id || "");
      select.value = selectedDeviceId;
      select.disabled = devices.length === 0;
      if (selectedDeviceId) {
        await refreshSelectedDevice(context, activeDevices.get(selectedDeviceId));
      } else {
        await refreshSelectedDevice(context, null);
        if (sequence === initializationSequence) {
          message("No independently approved active device is available. Device registration and approval must finish first.", "warning");
        }
      }
    } catch (error) {
      if (sequence === initializationSequence) {
        message(error instanceof Error ? error.message : "OFFLINE_WORKSPACE_UNAVAILABLE", "error");
      }
    }

    if (select.dataset.bound !== "true") {
      select.addEventListener("change", () => { void refreshSelectedDevice(); });
      queueList.addEventListener("click", event => {
        if (!(event.target instanceof Element)) return;
        const button = event.target.closest("[data-sync-batch]");
        if (!button || button.disabled) return;
        void retryBatch(button.dataset.syncBatch, button);
      });
      select.dataset.bound = "true";
    }
  };
})();
