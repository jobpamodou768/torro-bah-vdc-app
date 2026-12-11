(function () {
  "use strict";

  const today = () => new Date().toISOString().slice(0, 10);
  const byId = id => document.getElementById(id);

  function setMessage(message, state = "info") {
    const node = byId("researchDeviceMessage");
    if (!node) return;
    node.textContent = message;
    node.dataset.state = state;
  }

  function addText(parent, tag, text, className) {
    const node = document.createElement(tag);
    node.textContent = text;
    if (className) node.className = className;
    parent.append(node);
    return node;
  }

  async function invokeGateway(client, route, body) {
    if (!client?.functions?.invoke) throw new Error("EDGE_FUNCTION_CLIENT_UNAVAILABLE");
    const { data, error } = await client.functions.invoke(
      "research-device-gateway/" + route,
      { body },
    );
    if (error) {
      const message = error.message || "DEVICE_GATEWAY_UNAVAILABLE";
      throw new Error(message);
    }
    if (!data || typeof data !== "object") throw new Error("DEVICE_GATEWAY_RESPONSE_INVALID");
    return data;
  }

  function pendingStorageKey(userId, vdcId, assignmentId) {
    return ["torro-bah-research-device-pending-v1", userId, vdcId, assignmentId].join(":");
  }

  function readPending(key) {
    try {
      const value = localStorage.getItem(key);
      return value ? JSON.parse(value) : null;
    } catch {
      throw new Error("PENDING_DEVICE_STATE_UNAVAILABLE");
    }
  }

  function writePending(key, value) {
    try {
      localStorage.setItem(key, JSON.stringify(value));
    } catch {
      throw new Error("PENDING_DEVICE_STATE_UNAVAILABLE");
    }
  }

  async function loadAssignments(client, vdcId, userId, select) {
    const { data: assignments, error } = await client
      .from("research_enumerator_assignments")
      .select("id,study_id,fieldwork_authorization_id,assignment_start,assignment_end,status")
      .eq("vdc_id", vdcId)
      .eq("enumerator_user_id", userId)
      .eq("status", "active")
      .order("assignment_start", { ascending: false });
    if (error) throw new Error("ASSIGNMENT_LIST_UNAVAILABLE");
    select.replaceChildren();
    const placeholder = document.createElement("option");
    placeholder.value = "";
    placeholder.textContent = "Select an approved fieldwork assignment";
    select.append(placeholder);
    const currentAssignments = (assignments || []).filter(item =>
      item.assignment_end >= today() && item.assignment_start <= today()
    );
    if (!currentAssignments.length) {
      const empty = document.createElement("option");
      empty.value = "";
      empty.textContent = "No current approved assignment is available";
      select.append(empty);
      select.disabled = true;
      return new Map();
    }
    const authIds = [...new Set(currentAssignments.map(item => item.fieldwork_authorization_id))];
    const studyIds = [...new Set(currentAssignments.map(item => item.study_id))];
    const [authResult, studyResult] = await Promise.all([
      client.from("research_fieldwork_authorizations")
        .select("id,study_id,status,fieldwork_start,fieldwork_end")
        .eq("vdc_id", vdcId).in("id", authIds).eq("status", "authorized"),
      client.from("research_studies")
        .select("id,study_code,title,status")
        .eq("vdc_id", vdcId).in("id", studyIds),
    ]);
    if (authResult.error || studyResult.error) throw new Error("APPROVED_FIELDWORK_LIST_UNAVAILABLE");
    const authMap = new Map((authResult.data || []).map(item => [item.id, item]));
    const studyMap = new Map((studyResult.data || []).map(item => [item.id, item]));
    const eligible = new Map();
    for (const assignment of currentAssignments) {
      const authorization = authMap.get(assignment.fieldwork_authorization_id);
      const study = studyMap.get(assignment.study_id);
      if (!authorization || !study || !["approved", "active"].includes(study.status)
        || authorization.study_id !== assignment.study_id
        || authorization.fieldwork_start > today() || authorization.fieldwork_end < today()) continue;
      eligible.set(assignment.id, { ...assignment, authorization, study });
      const option = document.createElement("option");
      option.value = assignment.id;
      option.textContent = (study.study_code || study.title) + " — " + study.title
        + " (assignment " + assignment.assignment_start + " to " + assignment.assignment_end + ")";
      select.append(option);
    }
    select.disabled = eligible.size === 0;
    if (!eligible.size) {
      const empty = document.createElement("option");
      empty.value = "";
      empty.textContent = "No currently authorised study assignment is available";
      select.append(empty);
    }
    return eligible;
  }

  async function loadDevices(client, vdcId, userId, canManage) {
    let query = client.from("research_device_registrations")
      .select("id,user_id,study_id,assignment_id,device_label,platform,status,created_at,proof_verified_at,approved_at,revoked_at")
      .eq("vdc_id", vdcId)
      .order("created_at", { ascending: false });
    if (!canManage) query = query.eq("user_id", userId);
    const { data, error } = await query;
    if (error) throw new Error("DEVICE_LIST_UNAVAILABLE");
    return Array.isArray(data) ? data : [];
  }

  function renderDevices(devices, list, canManage) {
    list.replaceChildren();
    if (!devices.length) {
      addText(list, "p", "No device registrations are visible for this VDC and account.", "hint");
      return;
    }
    for (const device of devices) {
      const card = document.createElement("article");
      card.className = "research-device-card";
      addText(card, "h4", device.device_label || "Registered device");
      addText(card, "p", "Status: " + device.status.replaceAll("_", " ")
        + " · Platform: " + device.platform, "hint");
      addText(card, "p", "Registered: " + new Date(device.created_at).toLocaleString(), "hint");
      if (device.proof_verified_at) addText(card, "p",
        "Cryptographic proof verified: " + new Date(device.proof_verified_at).toLocaleString(), "hint");
      if (device.approved_at) addText(card, "p",
        "Independently approved: " + new Date(device.approved_at).toLocaleString(), "hint");
      if (canManage && device.status === "pending_approval") {
        const actions = document.createElement("div");
        actions.className = "form-actions";
        const approve = document.createElement("button");
        approve.type = "button";
        approve.textContent = "Approve device";
        approve.dataset.deviceAction = "approve";
        approve.dataset.deviceId = device.id;
        approve.className = "primary";
        const reject = document.createElement("button");
        reject.type = "button";
        reject.textContent = "Reject device";
        reject.dataset.deviceAction = "reject";
        reject.dataset.deviceId = device.id;
        reject.className = "danger";
        actions.append(approve, reject);
        card.append(actions);
      } else if (canManage && device.status === "active") {
        const revoke = document.createElement("button");
        revoke.type = "button";
        revoke.textContent = "Revoke device";
        revoke.dataset.deviceAction = "revoke";
        revoke.dataset.deviceId = device.id;
        revoke.className = "danger";
        card.append(revoke);
      }
      list.append(card);
    }
  }

  async function decideDevice(client, vdcId, deviceId, decision) {
    let reason = null;
    if (decision !== "approve") {
      reason = window.prompt("Enter the written reason for " + decision + " (at least 5 characters):");
      if (reason === null) return false;
      if (reason.trim().length < 5 || reason.trim().length > 1000) {
        setMessage("A written reason of 5–1,000 characters is required.", "warning");
        return false;
      }
    } else if (!window.confirm("Approve this device? It must belong to a different enumerator.")) {
      return false;
    }
    const { error } = await client.rpc("research_decide_device_registration", {
      p_vdc_id: vdcId,
      p_device_id: deviceId,
      p_decision: decision,
      p_reason: reason?.trim() || null,
    });
    if (error) throw new Error(error.message || "DEVICE_DECISION_FAILED");
    return true;
  }

  async function enrollDevice({ client, user, vdcId, assignment, label, button }) {
    const key = pendingStorageKey(user.id, vdcId, assignment.id);
    let pending = readPending(key);
    const queue = window.ResearchOfflineQueue;
    if (!queue) throw new Error("RESEARCH_OFFLINE_QUEUE_MODULE_UNAVAILABLE");
    const localId = pending?.local_device_id || crypto.randomUUID();
    const localIdentity = {
      user_id: user.id, vdc_id: vdcId, study_id: assignment.study_id,
      assignment_id: assignment.id, device_id: localId, key_version: 1,
    };
    if (!pending) {
      const prepared = await queue.prepareResearchOfflineDevice({
        identity: localIdentity, local_device_id: localId,
      });
      pending = { local_device_id: localId, step: "start" };
      writePending(key, pending);
      pending.signing_public_jwk = prepared.signingPublicJwk;
      pending.agreement_public_jwk = prepared.agreementPublicJwk;
      writePending(key, pending);
    }

    if (pending.step === "start") {
      setMessage("Requesting a one-time device proof challenge...");
      const started = await invokeGateway(client, "enrolment/start", {
        vdc_id: vdcId,
        study_id: assignment.study_id,
        fieldwork_authorization_id: assignment.fieldwork_authorization_id,
        assignment_id: assignment.id,
        device_label: label,
        platform: "pwa",
        signing_public_jwk: pending.signing_public_jwk,
        agreement_public_jwk: pending.agreement_public_jwk,
      });
      if (!started.device_id || !started.challenge_id || !started.signed_envelope) {
        throw new Error("DEVICE_ENROLMENT_RESPONSE_INVALID");
      }
      pending = {
        ...pending,
        step: "proof",
        device_id: started.device_id,
        challenge_id: started.challenge_id,
        signed_envelope: started.signed_envelope,
      };
      writePending(key, pending);
    }

    const deviceIdentity = { ...localIdentity, device_id: pending.device_id };
    await queue.bindResearchOfflineDeviceRegistration({
      identity: deviceIdentity,
      local_device_id: pending.local_device_id,
    });
    setMessage("Signing the one-time device challenge...");
    const signature = await queue.signResearchOfflineDeviceEnvelope({
      identity: deviceIdentity,
      signedEnvelope: pending.signed_envelope,
    });
    const verified = await invokeGateway(client, "enrolment/verify", {
      challenge_id: pending.challenge_id,
      nonce: pending.signed_envelope.nonce,
      signature,
    });
    if (verified.status !== "pending_approval") throw new Error("DEVICE_PROOF_COMPLETION_UNCONFIRMED");
    localStorage.removeItem(key);
    return verified;
  }

  let lastContext = null;
  let currentAssignments = new Map();
  window.initializeResearchDeviceWorkspace = async function (context) {
    const panel = document.querySelector('[data-research-panel="devices"]');
    const form = byId("researchDeviceEnrollmentForm");
    const workspace = byId("researchDeviceEnrollmentWorkspace");
    const assignmentSelect = byId("researchDeviceAssignment");
    const list = byId("researchDeviceList");
    if (!panel || !form || !workspace || !assignmentSelect || !list) return;
    lastContext = context;
    const client = context?.supabaseClient;
    const user = context?.user;
    const vdcId = context?.vdcId;
    const permissions = context?.permissions instanceof Set
      ? context.permissions : new Set(context?.permissions || []);
    const canCollect = permissions.has("collect_research");
    const canManage = permissions.has("manage_research_enumerator_assignments");
    workspace.hidden = !canCollect;
    if (!client || !user?.id || !vdcId || (!canCollect && !canManage)) {
      setMessage("No device registration or management permission is assigned to this account.", "warning");
      list.replaceChildren();
      return;
    }

    let assignments = new Map();
    try {
      if (canCollect) assignments = await loadAssignments(client, vdcId, user.id, assignmentSelect);
      else assignmentSelect.disabled = true;
      currentAssignments = assignments;
      const devices = await loadDevices(client, vdcId, user.id, canManage);
      renderDevices(devices, list, canManage);
      setMessage(canCollect
        ? "Device registration is available for your current approved assignments. Every new device still requires independent VDC approval."
        : "Device management is available. Approval and revocation decisions are recorded in the VDC audit history.");
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "DEVICE_WORKSPACE_UNAVAILABLE", "error");
    }

    if (form.dataset.bound !== "true") {
      form.addEventListener("submit", async event => {
        event.preventDefault();
        const active = lastContext;
        const activePermissions = active?.permissions instanceof Set
          ? active.permissions : new Set(active?.permissions || []);
        if (!active || !activePermissions.has("collect_research")) return;
        const selected = assignmentSelect.value;
        const assignment = currentAssignments.get(selected);
        const label = byId("researchDeviceLabel")?.value?.trim();
        const button = byId("researchDeviceEnrollButton");
        if (!assignment || !label || label.length < 2 || label.length > 100) {
          setMessage("Select a current authorised assignment and enter a valid device label.", "warning");
          return;
        }
        button.disabled = true;
        try {
          const result = await enrollDevice({
            client: active.supabaseClient, user: active.user, vdcId: active.vdcId,
            assignment, label, button
          });
          setMessage("Device proof verified. The device is now waiting for independent VDC approval; collection remains disabled.", "success");
          const canManageNow = activePermissions.has("manage_research_enumerator_assignments");
          const devices = await loadDevices(active.supabaseClient, active.vdcId, active.user.id, canManageNow);
          renderDevices(devices, list, canManageNow);
          form.reset();
        } catch (error) {
          setMessage(error instanceof Error
            ? "Device registration was not completed: " + error.message
            : "Device registration was not completed. Check the connection and retry.", "error");
        } finally {
          button.disabled = false;
        }
      });
      list.addEventListener("click", async event => {
        if (!(event.target instanceof Element)) return;
        const button = event.target.closest("[data-device-action]");
        const active = lastContext;
        const activePermissions = active?.permissions instanceof Set
          ? active.permissions : new Set(active?.permissions || []);
        const canManageNow = activePermissions.has("manage_research_enumerator_assignments");
        if (!button || !canManageNow || !active) return;
        button.disabled = true;
        try {
          const ok = await decideDevice(active.supabaseClient, active.vdcId, button.dataset.deviceId, button.dataset.deviceAction);
          if (ok) {
            const devices = await loadDevices(active.supabaseClient, active.vdcId, active.user.id, canManageNow);
            renderDevices(devices, list, canManageNow);
            setMessage("Device decision recorded successfully.", "success");
          }
        } catch (error) {
          setMessage(error instanceof Error ? error.message : "DEVICE_DECISION_FAILED", "error");
        } finally {
          button.disabled = false;
        }
      });
      form.dataset.bound = "true";
    }
  };
})();
