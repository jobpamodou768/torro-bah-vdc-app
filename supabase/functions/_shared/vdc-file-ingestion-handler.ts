import { readBoundedRequestBody, validateVdcFile } from "./vdc-file-validation.ts";

const PHOTO_MAX = 5 * 1024 * 1024;
const DOCUMENT_MAX = 15 * 1024 * 1024;
const FORM_OVERHEAD = 64 * 1024;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const DOCUMENT_CATEGORIES = new Set([
  "invoice","quotation","payment_voucher","receipt","delivery_note",
  "completion_certificate","bank_deposit_slip","withdrawal_evidence",
  "transfer_confirmation","approval_evidence","construction_document",
  "code_of_conduct","other","constitution","governance_policy",
  "meeting_minutes","meeting_attendance","resolution",
  "correspondence_incoming","correspondence_outgoing","project_proposal",
  "project_agreement","project_report","project_supporting",
  "procurement_document","asset_record","stakeholder_document",
  "general_record","disciplinary_procedure",
]);
const FINANCE_CATEGORIES = new Set([
  "invoice","quotation","payment_voucher","receipt","delivery_note",
  "completion_certificate","bank_deposit_slip","withdrawal_evidence",
  "transfer_confirmation","approval_evidence",
]);
const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, apikey, x-client-info, content-type, x-upload-kind",
  "access-control-allow-methods": "POST, OPTIONS",
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
};

function reply(status: number, payload: Record<string, unknown>) {
  return new Response(JSON.stringify(payload), { status, headers: corsHeaders });
}
function requiredText(value: FormDataEntryValue | null, max: number, code: string): string {
  if (typeof value !== "string" || value.length < 1 || value.length > max || value.trim() !== value) {
    throw new TypeError(code);
  }
  return value;
}
function validDate(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const date = new Date(value + "T00:00:00.000Z");
  return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value;
}
function safeOldPhotoPath(path: string | null, vdcId: string, memberId: string): boolean {
  if (!path) return false;
  const parts = path.split("/");
  return parts.length === 3 && parts[0] === vdcId && parts[1] === memberId
    && /^[A-Za-z0-9._-]{1,100}$/.test(parts[2]);
}
async function recordCleanup(serviceClient: any, details: Record<string, unknown>) {
  try {
    const { error } = await serviceClient.from("vdc_file_cleanup_queue").insert(details);
    if (error) console.error("VDC file cleanup receipt could not be persisted.");
  } catch {
    console.error("VDC file cleanup receipt could not be persisted.");
  }
}
async function removeStorageObject(serviceClient: any, bucket: string, path: string) {
  try {
    const { error } = await serviceClient.storage.from(bucket).remove([path]);
    return { error: error ?? null };
  } catch (error) {
    return { error };
  }
}
function checkFormKeys(form: FormData, allowed: string[]): boolean {
  const allowedSet = new Set(allowed);
  for (const key of form.keys()) {
    if (!allowedSet.has(key) || form.getAll(key).length !== 1) return false;
  }
  return true;
}

export function createVdcFileIngestionHandler(dependencies: {
  createClientImpl: any;
  envReader: (name: string) => string | undefined;
  uuid?: () => string;
}) {
  const makeUuid = dependencies.uuid ?? (() => crypto.randomUUID());
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response("ok", { status: 200, headers: corsHeaders });
    if (req.method !== "POST") return reply(405, { error: "METHOD_NOT_ALLOWED" });

    let uploadedBucket: "vdc-documents" | "vdc-member-photos" | null = null;
    let uploadedPath: string | null = null;
    let serviceClient: any = null;
    const cleanupContext: Record<string, unknown> = {};
    try {
      const kind = req.headers.get("x-upload-kind");
      if (kind !== "member-photo" && kind !== "document") return reply(400, { error: "UPLOAD_KIND_INVALID" });
      const maxBytes = kind === "member-photo" ? PHOTO_MAX : DOCUMENT_MAX;
      const contentType = req.headers.get("content-type") ?? "";
      if (!/^multipart\/form-data\s*;/i.test(contentType)) return reply(415, { error: "MULTIPART_FORM_DATA_REQUIRED" });

      const supabaseUrl = dependencies.envReader("SUPABASE_URL");
      const anonKey = dependencies.envReader("SUPABASE_ANON_KEY");
      const serviceKey = dependencies.envReader("SUPABASE_SERVICE_ROLE_KEY");
      const authorization = req.headers.get("authorization");
      if (!supabaseUrl || !anonKey || !serviceKey || !authorization?.startsWith("Bearer ")) {
        return reply(503, { error: "INGESTION_CONFIGURATION_OR_AUTH_MISSING" });
      }
      const userClient = dependencies.createClientImpl(supabaseUrl, anonKey, {
        global: { headers: { Authorization: authorization } },
        auth: { persistSession: false, autoRefreshToken: false },
      });
      serviceClient = dependencies.createClientImpl(supabaseUrl, serviceKey, {
        auth: { persistSession: false, autoRefreshToken: false },
      });
      const { data: authData, error: authError } = await userClient.auth.getUser();
      if (authError || !authData?.user?.id) return reply(401, { error: "AUTHENTICATION_REQUIRED" });
      const userId = authData.user.id;
      cleanupContext.actor_user_id = userId;

      const rawBody = await readBoundedRequestBody(req, maxBytes + FORM_OVERHEAD);
      const multipartBuffer = new ArrayBuffer(rawBody.byteLength);
      new Uint8Array(multipartBuffer).set(rawBody);
      const formRequest = new Request("https://upload.invalid/", {
        method: "POST", headers: { "content-type": contentType }, body: multipartBuffer,
      });
      let form: FormData;
      try {
        form = await formRequest.formData();
      } catch {
        return reply(400, { error: "MULTIPART_BODY_INVALID" });
      }
      const allowedFields = kind === "member-photo"
        ? ["kind", "vdc_id", "member_id", "file"]
        : ["kind", "vdc_id", "document_title", "document_category", "description", "document_date", "file"];
      if (!checkFormKeys(form, allowedFields)) return reply(400, { error: "MULTIPART_FIELDS_INVALID" });
      if (form.get("kind") !== kind) return reply(400, { error: "UPLOAD_KIND_MISMATCH" });

      const vdcId = requiredText(form.get("vdc_id"), 36, "VDC_ID_INVALID");
      if (!UUID.test(vdcId)) return reply(400, { error: "VDC_ID_INVALID" });
      cleanupContext.vdc_id = vdcId;
      const fileEntry = form.get("file");
      if (!(fileEntry instanceof File)) return reply(400, { error: "FILE_REQUIRED" });
      const originalName = fileEntry.name;
      if (fileEntry.size > maxBytes || fileEntry.size < 1) return reply(413, { error: "FILE_SIZE_INVALID" });

      let memberId: string | null = null;
      let member: any = null;
      let title: string | null = null;
      let category: string | null = null;
      let description = "";
      let dateValue: string | null = null;

      if (kind === "member-photo") {
        memberId = requiredText(form.get("member_id"), 36, "MEMBER_ID_INVALID");
        if (!UUID.test(memberId)) return reply(400, { error: "MEMBER_ID_INVALID" });
        cleanupContext.member_id = memberId;
        const { data: canManage, error: permissionError } = await userClient.rpc("has_vdc_permission", {
          requested_permission: "manage_members", target_vdc_id: vdcId,
        });
        if (permissionError || canManage !== true) return reply(403, { error: "MANAGE_MEMBERS_PERMISSION_REQUIRED" });
        const { data, error } = await serviceClient.from("members")
          .select("id,vdc_id,photo_path").eq("id", memberId).eq("vdc_id", vdcId).maybeSingle();
        if (error) throw new Error("MEMBER_LOOKUP_FAILED");
        if (!data) return reply(404, { error: "VDC_MEMBER_NOT_FOUND" });
        member = data;
      } else {
        title = requiredText(form.get("document_title"), 200, "DOCUMENT_TITLE_INVALID");
        if (title.length < 3) return reply(400, { error: "DOCUMENT_TITLE_INVALID" });
        category = requiredText(form.get("document_category"), 64, "DOCUMENT_CATEGORY_INVALID");
        if (!DOCUMENT_CATEGORIES.has(category)) return reply(400, { error: "DOCUMENT_CATEGORY_INVALID" });
        cleanupContext.document_category = category;
        const descriptionValue = form.get("description");
        if (descriptionValue !== null && typeof descriptionValue !== "string") return reply(400, { error: "DESCRIPTION_INVALID" });
        description = typeof descriptionValue === "string" ? descriptionValue : "";
        if (description.length > 2000) return reply(400, { error: "DESCRIPTION_INVALID" });
        const dateField = form.get("document_date");
        if (dateField !== null && typeof dateField !== "string") return reply(400, { error: "DOCUMENT_DATE_INVALID" });
        if (typeof dateField === "string") {
          if (!validDate(dateField)) return reply(400, { error: "DOCUMENT_DATE_INVALID" });
          dateValue = dateField;
        }
        const permissionNames = FINANCE_CATEGORIES.has(category)
          ? ["manage_documents", "manage_finances", "create_payment_requests"]
          : ["manage_documents"];
        let permitted = false;
        for (const permission of permissionNames) {
          const { data, error } = await userClient.rpc("has_vdc_financial_permission", {
            target_vdc_id: vdcId, requested_permission: permission,
          });
          if (!error && data === true) { permitted = true; break; }
        }
        if (!permitted) return reply(403, { error: "DOCUMENT_UPLOAD_PERMISSION_REQUIRED" });
      }

      // Expensive byte copying, hashing and file inspection happen only after
      // authentication, active VDC permission, and target-record checks.
      const bytes = new Uint8Array(await fileEntry.arrayBuffer());
      const validated = await validateVdcFile(bytes, kind, originalName);
      const objectId = makeUuid();
      if (!UUID.test(objectId)) throw new Error("SERVER_UUID_INVALID");

      if (kind === "member-photo" && memberId && member) {
        const path = vdcId + "/" + memberId + "/" + objectId + "." + validated.extension;
        uploadedBucket = "vdc-member-photos"; uploadedPath = path;
        const { error: uploadError } = await serviceClient.storage.from("vdc-member-photos").upload(path, validated.bytes, {
          upsert: false, contentType: validated.mimeType, cacheControl: "3600",
        });
        if (uploadError) throw new Error("PHOTO_OBJECT_UPLOAD_FAILED");
        const { error: updateError, count } = await userClient.from("members")
          .update({ photo_path: path, photo_uploaded_at: new Date().toISOString() }, { count: "exact" })
          .eq("id", memberId).eq("vdc_id", vdcId);
        let linkConfirmed = !updateError && count === 1;
        if (!updateError && !linkConfirmed) {
          const verification = await serviceClient.from("members")
            .select("photo_path").eq("id", memberId).eq("vdc_id", vdcId).maybeSingle();
          linkConfirmed = !verification.error && verification.data?.photo_path === path;
        }
        if (updateError || !linkConfirmed) {
          const cleanup = await removeStorageObject(serviceClient, "vdc-member-photos", path);
          uploadedPath = cleanup.error ? path : null;
          if (cleanup.error) await recordCleanup(serviceClient, { ...cleanupContext, storage_bucket: "vdc-member-photos", object_path: path, reason: "member_photo_link_failed", last_error: String(cleanup.error.message || "Storage cleanup failed").slice(0, 500) });
          return reply(409, { error: "MEMBER_PHOTO_LINK_FAILED", cleanup_pending: Boolean(cleanup.error) });
        }
        uploadedPath = null;
        let cleanupPending = false;
        if (member.photo_path && member.photo_path !== path && safeOldPhotoPath(member.photo_path, vdcId, memberId)) {
          const cleanup = await removeStorageObject(serviceClient, "vdc-member-photos", member.photo_path);
          cleanupPending = Boolean(cleanup.error);
          if (cleanup.error) await recordCleanup(serviceClient, { ...cleanupContext, storage_bucket: "vdc-member-photos", object_path: member.photo_path, reason: "previous_member_photo_cleanup_failed", last_error: String(cleanup.error.message || "Storage cleanup failed").slice(0, 500) });
        } else if (member.photo_path && member.photo_path !== path) {
          cleanupPending = true;
          await recordCleanup(serviceClient, { ...cleanupContext, storage_bucket: "vdc-member-photos", object_path: member.photo_path, reason: "legacy_member_photo_path_manual_review" });
        }
        return reply(200, {
          ok: true, kind, member_id: memberId, storage_path: path,
          mime_type: validated.mimeType, file_size_bytes: validated.bytes.length, sha256: validated.sha256,
          validation_level: validated.validationLevel, cleanup_pending: cleanupPending,
        });
      }

      if (kind === "document" && title && category) {
        const path = vdcId + "/" + category + "/" + userId + "/" + objectId + "." + validated.extension;
        uploadedBucket = "vdc-documents"; uploadedPath = path;
        const { error: uploadError } = await serviceClient.storage.from("vdc-documents").upload(path, validated.bytes, {
          upsert: false, contentType: validated.mimeType, cacheControl: "3600",
        });
        if (uploadError) throw new Error("DOCUMENT_OBJECT_UPLOAD_FAILED");
        const { error: metadataError } = await serviceClient.from("vdc_documents").insert({
          vdc_id: vdcId, document_title: title, document_category: category,
          original_file_name: originalName, storage_path: path, mime_type: validated.mimeType,
          file_size_bytes: validated.bytes.length, description: description || null,
          document_date: dateValue, uploaded_by: userId,
        });
        if (metadataError) {
          const cleanup = await removeStorageObject(serviceClient, "vdc-documents", path);
          uploadedPath = cleanup.error ? path : null;
          if (cleanup.error) await recordCleanup(serviceClient, { ...cleanupContext, storage_bucket: "vdc-documents", object_path: path, reason: "document_metadata_registration_failed", last_error: String(cleanup.error.message || "Storage cleanup failed").slice(0, 500) });
          return reply(409, { error: "DOCUMENT_METADATA_REGISTRATION_FAILED", cleanup_pending: Boolean(cleanup.error) });
        }
        uploadedPath = null;
        return reply(200, {
          ok: true, kind, storage_path: path, mime_type: validated.mimeType,
          file_size_bytes: validated.bytes.length, sha256: validated.sha256,
          validation_level: validated.validationLevel, cleanup_pending: false,
        });
      }
      return reply(400, { error: "UPLOAD_REQUEST_INVALID" });
    } catch (error) {
      let cleanupPending = false;
      if (uploadedBucket && uploadedPath && serviceClient) {
        const cleanup = await removeStorageObject(serviceClient, uploadedBucket, uploadedPath);
        cleanupPending = Boolean(cleanup.error);
        if (cleanup.error) await recordCleanup(serviceClient, { ...cleanupContext, storage_bucket: uploadedBucket, object_path: uploadedPath, reason: "unexpected_upload_failure_cleanup", last_error: String(cleanup.error.message || "Storage cleanup failed").slice(0, 500) });
      }
      const code = error instanceof Error ? error.message : "UPLOAD_FAILED";
      if (code === "FILE_TOO_LARGE" || code === "FILE_SIZE_INVALID") return reply(413, { error: code });
      if (/^(VDC_ID|MEMBER_ID|DOCUMENT_TITLE|DOCUMENT_CATEGORY|DESCRIPTION|DOCUMENT_DATE)_INVALID$/.test(code)
        || code === "CONTENT_LENGTH_INVALID" || code === "REQUEST_BODY_REQUIRED"
        || code === "MULTIPART_BODY_INVALID" || code === "MULTIPART_FIELDS_INVALID") {
        return reply(400, { error: code, cleanup_pending: cleanupPending });
      }
      if (["FILE_", "PNG_", "JPEG_", "WEBP_", "PDF_", "TEXT_", "IMAGE_"].some(prefix => code.startsWith(prefix))) {
        return reply(400, { error: code, cleanup_pending: cleanupPending });
      }
      return reply(500, { error: "UPLOAD_FAILED", cleanup_pending: cleanupPending });
    }
  };
}
