(function () {
  "use strict";
  const previousInitialize = window.initializeResearchModule;
  if (typeof previousInitialize !== "function" || window.__researchDeviceEnrolmentLoaded) return;
  window.__researchDeviceEnrolmentLoaded = true;

  const el = (tag, text, className) => {
    const node = document.createElement(tag);
    if (text !== undefined) node.textContent = text;
    if (className) node.className = className;
    return node;
  };
  const canonical = value => {
    if (Array.isArray(value)) return value.map(canonical);
    if (value && typeof value === "object") {
      return Object.fromEntries(Object.keys(value).sort().map(key => [key, canonical(value[key])]));
    }
    return value;
  };
  const canonicalJson = value => JSON.stringify(canonical(value));
  const encodeBase64Url = bytes => {
    let binary = "";
    for (const byte of bytes) binary += String.fromCharCode(byte);
    return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
  };

  async function initialise(context) {
    const client = context?.supabaseClient;
    const userId = context?.user?.id;
    const vdcId = context?.vdcId;
    const page = document.querySelector('#research [data-research-panel="devices"]');
    if (!client || !userId || !vdcId || !page) return;

    let permissions = [];
    try {
      const result = await client.rpc("get_my_vdc_permissions", { target_vdc_id: vdcId });
      if (result.error || !Array.isArray(result.data)) return;
      permissions = result.data.map(row => row.permission_code);
    } catch { return; }
    const canEnrol = permissions.includes("collect_research");
    if (!canEnrol) return;

    let section = page.querySelector("#researchDeviceEnrolmentWorkspace");
    if (!section) {
      section = el("section", undefined, "research-study-section");
      section.id = "researchDeviceEnrolmentWorkspace";
      section.append(el("h3", "Register this device"));
      const note = el("p", "Only an enumerator with an active, approved fieldwork assignment can register a device. The device will remain pending until a separate authorised VDC device manager approves it. Private keys stay on this browser. Interrupted enrolment can resume here while the saved keys remain; there is no backup or cross-device recovery.", "notice warning");
      section.append(note);
      const status = el("p", "Checking this device's enrolment readiness…", "notice");
      status.id = "researchDeviceEnrolmentStatus";
      status.setAttribute("role", "status");
      status.setAttribute("aria-live", "polite");
      section.append(status);

      const form = el("form");
      form.id = "researchDeviceEnrolmentForm";
      form.className = "record-form";
      const assignmentField = el("div", undefined, "field");
      const assignmentLabel = el("label", "Your active approved fieldwork assignment");
      assignmentLabel.htmlFor = "researchDeviceAssignment";
      const assignment = el("select");
      assignment.id = "researchDeviceAssignment";
      assignment.required = true;
      assignment.append(new Option("Loading your assignments…", ""));
      assignmentField.append(assignmentLabel, assignment);
      const labelField = el("div", undefined, "field");
      const labelLabel = el("label", "Device name");
      labelLabel.htmlFor = "researchDeviceLabel";
      const label = el("input");
      label.id = "researchDeviceLabel";
      label.maxLength = 100;
      label.minLength = 2;
      label.required = true;
      label.autocomplete = "off";
      label.value = "My research device";
      labelField.append(labelLabel, label);
      const platformField = el("div", undefined, "field");
      const platformLabel = el("label", "Device platform");
      platformLabel.htmlFor = "researchDevicePlatform";
      const platform = el("select");
      platform.id = "researchDevicePlatform";
      for (const [value, text] of [["pwa","Installed web app"],["android","Android browser"],["ios","iPhone / iPad"],["desktop","Desktop browser"],["other","Other"]]) {
        const option = new Option(text, value);
        platform.append(option);
      }
      platform.value = /android/i.test(navigator.userAgent) ? "android" : "pwa";
      platformField.append(platformLabel, platform);
      const submit = el("button", "Generate keys and request enrolment", "primary");
      submit.type = "submit";
      submit.id = "researchDeviceEnrolmentSubmit";
      form.append(assignmentField, labelField, platformField, submit);
      section.append(form);
      page.insertBefore(section, page.firstChild);
    }

    const status = section.querySelector("#researchDeviceEnrolmentStatus");
    const form = section.querySelector("#researchDeviceEnrolmentForm");
    const assignmentSelect = section.querySelector("#researchDeviceAssignment");
    const submit = section.querySelector("#researchDeviceEnrolmentSubmit");
    const say = (message, state = "info") => {
      status.textContent = message;
      status.dataset.state = state;
    };
    const today = new Date().toISOString().slice(0, 10);
    const [assignmentResult, studyResult, authorizationResult] = await Promise.all([
      client.from("research_enumerator_assignments")
        .select("id,study_id,fieldwork_authorization_id,assignment_start,assignment_end,status")
        .eq("vdc_id", vdcId).eq("enumerator_user_id", userId).eq("status", "active")
        ,
      client.from("research_studies").select("id,title,status").eq("vdc_id", vdcId),
      client.from("research_fieldwork_authorizations")
        .select("id,study_id,request_no,fieldwork_start,fieldwork_end,status")
        .eq("vdc_id", vdcId).eq("status", "authorized")
        
    ]);
    if (assignmentResult.error || studyResult.error || authorizationResult.error) {
      form.hidden = true;
      say("Your assignment and authorisation could not be verified. Device enrolment is locked.", "error");
      return;
    }
    const studies = new Map((studyResult.data || []).map(row => [row.id, row]));
    const authorizations = new Map((authorizationResult.data || []).filter(row => row.fieldwork_start <= today && row.fieldwork_end >= today).map(row => [row.id, row]));
    const assignments = (assignmentResult.data || []).filter(row => row.assignment_start <= today && row.assignment_end >= today).filter(row => {
      const study = studies.get(row.study_id);
      const auth = authorizations.get(row.fieldwork_authorization_id);
      return study && ["approved", "active"].includes(study.status)
        && auth && auth.study_id === row.study_id;
    });
    assignmentSelect.replaceChildren(new Option("Choose your approved assignment", ""));
    for (const row of assignments) {
      const study = studies.get(row.study_id);
      const auth = authorizations.get(row.fieldwork_authorization_id);
      const option = new Option(
        (study.title || "Approved study") + " · " + (auth.request_no || "Authorised fieldwork")
          + " · " + row.assignment_start + " to " + row.assignment_end,
        row.id
      );
      option.dataset.studyId = row.study_id;
      option.dataset.authorizationId = row.fieldwork_authorization_id;
      assignmentSelect.append(option);
    }
    if (!assignments.length) {
      form.hidden = true;
      say("No current approved fieldwork assignment was found for this account. Enrolment remains locked.", "warning");
      return;
    }
    say("Your active assignment is available. The server will independently recheck all study, instrument, membership and authorisation requirements.", "success");
    let pendingAttempt = null;

    // Resume only registrations owned by this signed-in user. RLS independently
    // enforces this scope; public JWKs are read from the server, never private keys.
    const ownDevicesResult = await client.from("research_device_registrations")
      .select("id,user_id,vdc_id,study_id,fieldwork_authorization_id,assignment_id,device_label,platform,key_version,status,proof_signing_public_key_jwk,public_key_jwk")
      .eq("vdc_id", vdcId).eq("user_id", userId)
      .in("status", ["pending_proof", "pending_approval", "active", "rejected", "revoked"]);
    if (ownDevicesResult.error) {
      say("Your existing device status could not be checked. Recovery is locked; no new keys were created.", "warning");
    }
    if (!ownDevicesResult.error) {
      try {
        const vaultModule = await import("./research-device-key-vault.mjs?v=2");
        const localVault = vaultModule.createResearchDeviceKeyVault();
        const interrupted = await localVault.listPendingForUser(userId, vdcId);
        await localVault.close();
        if (interrupted.length) {
          let localRecovery = section.querySelector("#researchDeviceLocalRecovery");
          if (!localRecovery) {
            localRecovery = el("section", undefined, "research-study-section");
            localRecovery.id = "researchDeviceLocalRecovery";
            localRecovery.append(el("h4", "Interrupted device enrolment"));
            section.insertBefore(localRecovery, form);
          }
          localRecovery.querySelectorAll("[data-local-recovery-row]").forEach(node => node.remove());
          for (const local of interrupted) {
            const assignment = assignments.find(item => item.id === local.assignmentId
              && item.study_id === local.studyId
              && item.fieldwork_authorization_id === local.authorizationId);
            const row = el("div", undefined, "record-card");
            row.dataset.localRecoveryRow = "true";
            row.append(el("strong", "Unfinished device registration"));
            row.append(el("p", "Saved keys found on this browser. No server approval has been granted."));
            if (assignment && local.signingPublicJwk && local.agreementPublicJwk) {
              const resume = el("button", "Resume interrupted enrolment", "secondary");
              resume.type = "button";
              resume.addEventListener("click", async () => {
                resume.disabled = true;
                let recoveryVault;
                try {
                  const current = await client.auth.getSession();
                  if (current.error || current.data?.session?.user?.id !== userId) {
                    throw new Error("Your sign-in session changed. Sign in again before recovery.");
                  }
                  const module = await import("./research-device-key-vault.mjs?v=2");
                  recoveryVault = module.createResearchDeviceKeyVault();
                  const saved = await recoveryVault.get(local.deviceId);
                  if (!saved || saved.userId !== userId || saved.vdcId !== vdcId
                    || saved.studyId !== local.studyId || saved.assignmentId !== local.assignmentId
                    || saved.authorizationId !== local.authorizationId || saved.keyVersion !== local.keyVersion
                    || !saved.signingPublicJwk || !saved.agreementPublicJwk) {
                    throw new Error("The original key record is incomplete or does not match this account. Recovery is locked.");
                  }
                  assignmentSelect.value = local.assignmentId;
                  section.querySelector("#researchDeviceLabel").value = "Recovered research device";
                  pendingAttempt = {
                    temporaryId: local.deviceId, deviceId: null, userId, vdcId,
                    studyId: local.studyId, assignmentId: local.assignmentId,
                    authorizationId: local.authorizationId,
                    signingPrivateKey: saved.signingPrivateKey,
                    signingPublicJwk: saved.signingPublicJwk,
                    agreementPublicJwk: saved.agreementPublicJwk
                  };
                  form.hidden = false;
                  submit.textContent = "Resume interrupted enrolment";
                  say("Original saved keys matched. Retrying the existing server enrolment safely; a live challenge will not be bypassed.", "info");
                  form.requestSubmit();
                } catch (error) {
                  say(error?.message || "Interrupted enrolment could not be resumed.", "warning");
                  resume.disabled = false;
                } finally {
                  try { await recoveryVault?.close(); } catch {}
                }
              });
              row.append(resume);
            } else {
              row.append(el("p", "The original assignment is no longer authorised, or saved public-key metadata is unavailable. Recovery is locked."));
            }
            localRecovery.append(row);
          }
        }
      } catch {
        say("Saved local enrolment recovery could not be checked. No new device keys were created.", "warning");
      }
    }
    if (ownDevicesResult.data?.length) {
      let recovery = section.querySelector("#researchDeviceRecovery");
      if (!recovery) {
        recovery = el("section", undefined, "research-study-section");
        recovery.id = "researchDeviceRecovery";
        recovery.append(el("h4", "Your registered research devices"));
        section.insertBefore(recovery, form);
      }
      recovery.querySelectorAll("[data-device-recovery-row]").forEach(node => node.remove());
      for (const device of ownDevicesResult.data) {
        const row = el("div", undefined, "record-card");
        row.dataset.deviceRecoveryRow = "true";
        const title = el("strong", device.device_label || "Research device");
        const detail = el("p", "Status: " + device.status.replaceAll("_", " ")
          + " · Platform: " + device.platform + " · Key version: " + device.key_version);
        row.append(title, detail);
        if (device.status === "pending_proof") {
          const assignment = assignments.find(item => item.id === device.assignment_id
            && item.study_id === device.study_id
            && item.fieldwork_authorization_id === device.fieldwork_authorization_id);
          if (assignment) {
            const resume = el("button", "Resume saved device proof", "secondary");
            resume.type = "button";
            resume.addEventListener("click", async () => {
              resume.disabled = true;
              let recoveryVault;
              try {
                const vaultModule = await import("./research-device-key-vault.mjs?v=2");
                recoveryVault = vaultModule.createResearchDeviceKeyVault();
                const saved = await recoveryVault.get(device.id);
                if (!saved || saved.userId !== userId || saved.vdcId !== vdcId
                  || saved.studyId !== device.study_id || saved.assignmentId !== device.assignment_id
                  || saved.keyVersion !== device.key_version) {
                  throw new Error("The matching private key is not available in this browser. Recovery is locked.");
                }
                const sessionCheck = await client.auth.getSession();
                if (sessionCheck.error || sessionCheck.data?.session?.user?.id !== userId) {
                  throw new Error("Your sign-in session changed. Sign in again before resuming.");
                }
                assignmentSelect.value = device.assignment_id;
                section.querySelector("#researchDeviceLabel").value = device.device_label || "My research device";
                section.querySelector("#researchDevicePlatform").value = device.platform;
                pendingAttempt = {
                  temporaryId: null, deviceId: device.id, userId, vdcId,
                  studyId: device.study_id, assignmentId: device.assignment_id,
                  authorizationId: device.fieldwork_authorization_id,
                  signingPrivateKey: saved.signingPrivateKey,
                  signingPublicJwk: device.proof_signing_public_key_jwk,
                  agreementPublicJwk: device.public_key_jwk
                };
                form.hidden = false;
                submit.textContent = "Resume saved device proof";
                say("Saved device key matched. Requesting a fresh server challenge; approval remains separate.", "info");
                form.requestSubmit();
              } catch (error) {
                say(error?.message || "Saved device proof could not be resumed.", "warning");
                resume.disabled = false;
              } finally {
                try { await recoveryVault?.close(); } catch {}
              }
            });
            row.append(resume);
          } else {
            row.append(el("p", "The original assignment is no longer currently authorised. Proof recovery is locked."));
          }
        } else if (device.status === "pending_approval") {
          row.append(el("p", "Proof is verified. A separate authorised VDC manager must decide; this account cannot approve its own device."));
        } else if (device.status === "active") {
          row.append(el("p", "Approved by the VDC. This status alone does not activate fieldwork or field interviews."));
        } else {
          row.append(el("p", "This device is " + device.status + ". It cannot be resumed."));
        }
        recovery.append(row);
      }
    }

    if (form.dataset.bound === "true") return;
    form.dataset.bound = "true";
    form.addEventListener("submit", async event => {
      event.preventDefault();
      if (submit.disabled) return;
      const selected = assignmentSelect.selectedOptions[0];
      if (!selected?.value || !form.reportValidity()) return;
      if (pendingAttempt && (pendingAttempt.assignmentId !== selected.value
        || pendingAttempt.studyId !== selected.dataset.studyId
        || pendingAttempt.authorizationId !== selected.dataset.authorizationId)) {
        say("A device enrolment is already in progress for another assignment. Complete or resolve that attempt before changing assignments.", "warning");
        return;
      }
      if (!window.isSecureContext || !crypto?.subtle || !window.indexedDB) {
        say("This browser does not provide secure WebCrypto and IndexedDB in this context. No device keys were created.", "error");
        return;
      }
      submit.disabled = true;
      let vault;
      let temporaryId;
      let gatewayStartAttempted = false;
      try {
        const sessionResult = await client.auth.getSession();
        const session = sessionResult.data?.session;
        if (sessionResult.error || session?.user?.id !== userId || !session.access_token) {
          throw new Error("Your sign-in session could not be verified. Sign in again.");
        }
        const config = window.TORRO_BAH_CONFIG || {};
        const supabaseUrl = config.supabaseUrl;
        const publishableKey = config.supabasePublishableKey;
        if (!supabaseUrl || !publishableKey) throw new Error("Secure service configuration is unavailable.");
        const vaultModule = await import("./research-device-key-vault.mjs?v=2");
        vault = vaultModule.createResearchDeviceKeyVault();

        if (!pendingAttempt) {
          const signing = await crypto.subtle.generateKey(
            { name: "ECDSA", namedCurve: "P-256" }, false, ["sign", "verify"]
          );
          const agreement = await crypto.subtle.generateKey(
            { name: "ECDH", namedCurve: "P-256" }, false, ["deriveBits"]
          );
          if (signing.privateKey.extractable || agreement.privateKey.extractable) {
            throw new Error("The browser did not create non-exportable private keys. Enrolment stopped.");
          }
          const signingPublicJwk = await crypto.subtle.exportKey("jwk", signing.publicKey);
          const agreementPublicJwk = await crypto.subtle.exportKey("jwk", agreement.publicKey);
          temporaryId = "pending-" + crypto.randomUUID();
          await vault.save({
            deviceId: temporaryId, userId, vdcId,
            studyId: selected.dataset.studyId,
            assignmentId: selected.value, authorizationId: selected.dataset.authorizationId, keyVersion: 1,
            signingPublicJwk, agreementPublicJwk,
            signingPrivateKey: signing.privateKey,
            agreementPrivateKey: agreement.privateKey
          });
          pendingAttempt = {
            temporaryId, deviceId: null, userId, vdcId,
            studyId: selected.dataset.studyId, assignmentId: selected.value,
            authorizationId: selected.dataset.authorizationId,
            signingPrivateKey: signing.privateKey,
            signingPublicJwk, agreementPublicJwk
          };
        }

        gatewayStartAttempted = true;
        const startResponse = await fetch(
          supabaseUrl.replace(/\/$/, "") + "/functions/v1/research-device-enrolment-gateway/enrolment/start",
          {
            method: "POST",
            headers: {
              "content-type": "application/json",
              apikey: publishableKey,
              authorization: "Bearer " + session.access_token
            },
            body: JSON.stringify({
              vdc_id: vdcId, study_id: pendingAttempt.studyId,
              fieldwork_authorization_id: pendingAttempt.authorizationId,
              assignment_id: pendingAttempt.assignmentId,
              device_label: section.querySelector("#researchDeviceLabel").value.trim(),
              platform: section.querySelector("#researchDevicePlatform").value,
              signing_public_jwk: pendingAttempt.signingPublicJwk,
              agreement_public_jwk: pendingAttempt.agreementPublicJwk
            })
          }
        );
        const startPayload = await startResponse.json().catch(() => ({}));
        if (!startResponse.ok || !startPayload.device_id || !startPayload.signed_envelope) {
          throw new Error(startPayload.error || "The enrolment request was not accepted. No approval was granted.");
        }
        if (pendingAttempt.deviceId && pendingAttempt.deviceId !== startPayload.device_id) {
          throw new Error("The server returned a different device identity. Enrolment is locked for review.");
        }
        if (!pendingAttempt.deviceId) {
          await vault.rebind(pendingAttempt.temporaryId, {
            deviceId: startPayload.device_id, userId, vdcId,
            studyId: pendingAttempt.studyId, assignmentId: pendingAttempt.assignmentId, keyVersion: 1
          });
          pendingAttempt.deviceId = startPayload.device_id;
          pendingAttempt.temporaryId = null;
        }

        const envelope = startPayload.signed_envelope;
        const signature = await crypto.subtle.sign(
          { name: "ECDSA", hash: "SHA-256" },
          pendingAttempt.signingPrivateKey,
          new TextEncoder().encode(canonicalJson(envelope))
        );
        const latestSession = await client.auth.getSession();
        if (latestSession.error || latestSession.data?.session?.user?.id !== userId
          || latestSession.data?.session?.access_token !== session.access_token) {
          throw new Error("Your session changed during enrolment. The proof was not submitted; retry after confirming your sign-in.");
        }
        const verifyResponse = await fetch(
          supabaseUrl.replace(/\/$/, "") + "/functions/v1/research-device-enrolment-gateway/enrolment/verify",
          {
            method: "POST",
            headers: {
              "content-type": "application/json",
              apikey: publishableKey,
              authorization: "Bearer " + session.access_token
            },
            body: JSON.stringify({
              challenge_id: startPayload.challenge_id,
              nonce: envelope.nonce,
              signature: encodeBase64Url(new Uint8Array(signature))
            })
          }
        );
        const verifyPayload = await verifyResponse.json().catch(() => ({}));
        if (!verifyResponse.ok || verifyPayload.status !== "pending_approval"
          || verifyPayload.device_id !== pendingAttempt.deviceId) {
          throw new Error(verifyPayload.error || "The proof could not be confirmed. Retry this same enrolment; the saved keys will be reused.");
        }
        pendingAttempt = null;
        say("Device proof verified. Your device is now pending independent VDC approval. Fieldwork is not enabled by this step.", "success");
        form.hidden = true;
      } catch (error) {
        if (pendingAttempt?.temporaryId && vault && !gatewayStartAttempted) {
          try { await vault.remove(pendingAttempt.temporaryId); } catch {}
          pendingAttempt = null;
        }
        if (pendingAttempt) {
          say((error?.message || "Device proof was not confirmed.")
            + " Your existing key pair is retained. Retry using the same assignment; do not clear this browser's site data.", "warning");
          submit.textContent = "Retry this device enrolment";
        } else {
          say(error?.message || "Device enrolment failed safely. No approval or fieldwork access was granted.", "error");
        }
      } finally {
        submit.disabled = false;
        try { await vault?.close(); } catch {}
      }
    });
  }

  window.initializeResearchModule = async function (context = {}) {
    await previousInitialize(context);
    await initialise(context);
  };
})();