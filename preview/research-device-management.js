(function () {
  "use strict";
  const originalInitialize = window.initializeResearchModule;
  if (typeof originalInitialize !== "function" || window.__researchDeviceOversightLoaded) return;
  window.__researchDeviceOversightLoaded = true;

  let generation = 0;
  let activeController = null;

  const el = (tag, value, className) => {
    const item = document.createElement(tag);
    if (value !== undefined) item.textContent = value;
    if (className) item.className = className;
    return item;
  };
  const current = (run, controller) =>
    run === generation && !controller.signal.aborted;

  async function initializeDeviceOversight(context) {
    const panel = document.getElementById("research");
    const page = panel?.querySelector('[data-research-panel="devices"]');
    if (!panel || !page || !context?.supabaseClient || !context?.vdcId || !context?.user?.id) return;

    const run = ++generation;
    activeController?.abort();
    const controller = new AbortController();
    activeController = controller;
    const client = context.supabaseClient;
    const vdcId = context.vdcId;
    const userId = context.user.id;
    const status = page.querySelector("#researchDeviceManagementStatus");
    const list = page.querySelector("#researchDeviceRegister");
    const events = page.querySelector("#researchDeviceAuditEvents");
    const refresh = page.querySelector("#researchDeviceRefresh");
    if (!status || !list || !events || !refresh) return;

    const say = (message, kind = "warning") => {
      if (!current(run, controller)) return;
      status.textContent = message;
      status.className = "notice " + kind;
    };
    const sessionMatches = async () => {
      try {
        const result = await client.auth.getSession();
        return current(run, controller) && !result.error
          && result.data?.session?.user?.id === userId;
      } catch { return false; }
    };
    const readPermissions = async () => {
      const result = await client.rpc("get_my_vdc_permissions", { target_vdc_id: vdcId });
      if (result.error || !Array.isArray(result.data)) throw new Error("DEVICE_PERMISSION_CHECK_FAILED");
      return result.data.map(item => item.permission_code);
    };
    const makeCard = (device, canManage) => {
      const card = el("article", undefined, "research-study-card");
      const heading = el("h4", device.device_label || "Unnamed device");
      const meta = el("p", [
        "Status: " + device.status,
        "Platform: " + device.platform,
        "Key version: " + device.key_version,
        "User: " + String(device.user_id).slice(0, 8),
        "Study: " + String(device.study_id).slice(0, 8),
        "Proof: " + (device.proof_verified_at ? "verified" : "not verified"),
        "Requested: " + new Date(device.created_at).toLocaleString()
      ].join(" · "), "hint");
      card.append(heading, meta);

      if (canManage && ["pending_proof", "pending_approval", "active"].includes(device.status)) {
        const reason = document.createElement("textarea");
        reason.rows = 2;
        reason.maxLength = 1000;
        reason.placeholder = device.status === "active"
          ? "Reason for revocation (required, at least 5 characters)"
          : "Decision note (required for rejection; optional for approval)";
        reason.setAttribute("aria-label", "Device decision reason");
        const actions = el("div", undefined, "research-action-row");
        const addAction = (label, decision, className) => {
          const button = el("button", label, className || "secondary");
          button.type = "button";
          button.addEventListener("click", () => decide(device, decision, reason.value), { signal: controller.signal });
          actions.append(button);
        };
        if (device.status === "pending_approval") addAction("Approve device", "approve", "primary");
        if (["pending_proof", "pending_approval"].includes(device.status)) addAction("Reject device", "reject");
        if (device.status === "active") addAction("Revoke device", "revoke");
        card.append(reason, actions);
      }
      return card;
    };

    async function load() {
      if (!await sessionMatches()) {
        controller.abort();
        return false;
      }
      say("Checking device-management permission…");
      let permissions;
      try { permissions = await readPermissions(); }
      catch { say("Device permissions could not be verified. Management is locked.", "error"); return false; }
      if (!current(run, controller)) return;
      if (!permissions.includes("manage_research_devices")) {
        list.replaceChildren(el("p", "Device oversight requires the separately assigned manage_research_devices permission.", "research-locked-note"));
        events.replaceChildren();
        say("This account does not have device-management permission.", "warning");
        return false;
      }

      const [deviceResult, eventResult] = await Promise.all([
        client.from("research_device_registrations")
          .select("id,vdc_id,user_id,study_id,assignment_id,device_label,platform,key_version,assurance_level,status,proof_verified_at,approved_at,created_at")
          .eq("vdc_id", vdcId).order("created_at", { ascending: false }).limit(100),
        client.from("research_device_events")
          .select("id,device_registration_id,actor_user_id,event_type,event_data,occurred_at")
          .eq("vdc_id", vdcId).order("occurred_at", { ascending: false }).limit(30)
      ]);
      if (!current(run, controller)) return;
      if (deviceResult.error || !Array.isArray(deviceResult.data)) {
        list.replaceChildren();
        say("Device register could not be loaded. No management actions are available.", "error");
        return false;
      }
      list.replaceChildren();
      if (!deviceResult.data.length) list.append(el("p", "No device registrations are recorded for this VDC."));
      else deviceResult.data.forEach(device => list.append(makeCard(device, !eventResult.error && Array.isArray(eventResult.data))));

      events.replaceChildren();
      if (eventResult.error || !Array.isArray(eventResult.data)) {
        events.append(el("p", "Device audit history could not be loaded. Review it before making a decision.", "research-locked-note"));
      } else if (!eventResult.data.length) {
        events.append(el("p", "No device events are recorded."));
      } else {
        eventResult.data.forEach(event => {
          const row = el("p", [
            new Date(event.occurred_at).toLocaleString(),
            event.event_type.replaceAll("_", " "),
            "device " + String(event.device_registration_id).slice(0, 8),
            "actor " + String(event.actor_user_id || "system").slice(0, 8)
          ].join(" · "), "hint");
          events.append(row);
        });
      }
      if (eventResult.error || !Array.isArray(eventResult.data)) {
        say("Device register loaded, but audit history is unavailable. Decisions are locked until audit history can be reviewed.", "warning");
        return false;
      }
      say("Device register and audit history refreshed. Approval requires independently verified proof and an active approved assignment; the database rechecks both.", "success");
      return true;
    }

    async function decide(device, decision, reason) {
      if (!current(run, controller) || !await sessionMatches()) {
        controller.abort();
        return;
      }
      const trimmed = String(reason || "").trim();
      if (["reject", "revoke"].includes(decision) && trimmed.length < 5) {
        say("A written reason of at least five characters is required.", "error");
        return;
      }
      if (trimmed.length > 1000) {
        say("Decision notes must not exceed 1,000 characters.", "error");
        return;
      }
      say("Submitting device decision…");
      let permissions;
      try { permissions = await readPermissions(); }
      catch { say("Permission could not be rechecked. The decision was not submitted.", "error"); return; }
      if (!current(run, controller) || !permissions.includes("manage_research_devices")) {
        say("Device-management permission is no longer available. The decision was not submitted.", "error");
        return;
      }
      let result;
      try {
        result = await client.rpc("research_decide_device_registration", {
          p_vdc_id: vdcId,
          p_device_id: device.id,
          p_decision: decision,
          p_reason: trimmed || null
        });
      } catch {
        say("The device decision request failed. Refresh the register before retrying.", "error");
        return;
      }
      if (!current(run, controller)) return;
      if (result.error || result.data !== device.id) {
        say("The device decision was not confirmed by the server. Refresh the register before retrying.", "error");
        return;
      }
      const refreshed = await load();
      if (!refreshed || !current(run, controller)) return;
      const verify = await client.from("research_device_registrations")
        .select("id,status").eq("id", device.id).eq("vdc_id", vdcId).maybeSingle();
      const expected = decision === "approve" ? "active" : decision === "reject" ? "rejected" : "revoked";
      if (verify.error || verify.data?.status !== expected) {
        say("The request was accepted but the resulting status could not be verified. Check the register before taking further action.", "error");
        return;
      }
      say("Device " + expected + " and register status verified.", "success");
    }

    refresh.addEventListener("click", load, { signal: controller.signal });
    const authListener = client.auth.onAuthStateChange((_event, session) => {
      if (!session?.user?.id || session.user.id !== userId) controller.abort();
    });
    controller.signal.addEventListener("abort", () => authListener.data?.subscription?.unsubscribe?.(), { once: true });
    await load();
  }

  window.initializeResearchModule = async function (context) {
    await originalInitialize(context);
    await initializeDeviceOversight(context);
  };
})();