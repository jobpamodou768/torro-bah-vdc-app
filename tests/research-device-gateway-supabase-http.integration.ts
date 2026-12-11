import { createResearchDeviceGatewayHandler } from "../supabase/functions/research-device-gateway/index.ts";

const url = Deno.env.get("SUPABASE_URL");
const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

if (!url || !anonKey || !serviceRoleKey) {
  throw new Error("LOCAL_SUPABASE_INTEGRATION_ENVIRONMENT_MISSING");
}

Deno.test("gateway authenticates against real local Supabase Auth and calls PostgREST permission RPC", async () => {
  const email = `research-http-${crypto.randomUUID()}@example.test`;
  const password = `Test-${crypto.randomUUID()}-Aa9!`;

  const createUserResponse = await fetch(`${url}/auth/v1/admin/users`, {
    method: "POST",
    headers: {
      apikey: serviceRoleKey,
      authorization: `Bearer ${serviceRoleKey}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({ email, password, email_confirm: true }),
  });
  if (!createUserResponse.ok) {
    throw new Error(`LOCAL_AUTH_USER_CREATE_FAILED:${createUserResponse.status}:${await createUserResponse.text()}`);
  }

  const signInResponse = await fetch(`${url}/auth/v1/token?grant_type=password`, {
    method: "POST",
    headers: { apikey: anonKey, "content-type": "application/json" },
    body: JSON.stringify({ email, password }),
  });
  if (!signInResponse.ok) {
    throw new Error(`LOCAL_AUTH_PASSWORD_SIGNIN_FAILED:${signInResponse.status}:${await signInResponse.text()}`);
  }
  const session = await signInResponse.json();
  if (typeof session.access_token !== "string" || !session.access_token) {
    throw new Error("LOCAL_AUTH_ACCESS_TOKEN_MISSING");
  }

  const handler = createResearchDeviceGatewayHandler();
  const body = {
    vdc_id: crypto.randomUUID(),
    device_id: crypto.randomUUID(),
    interview_id: crypto.randomUUID(),
    expected_revision: 1,
    batch_id: crypto.randomUUID(),
    answers: [{ question_id: "synthetic-question", value: "synthetic-answer" }],
  };

  const unauthenticated = await handler(new Request(`${url}/functions/v1/research-device-gateway/sync/challenge`, {
    method: "POST",
    headers: { authorization: "Bearer deliberately-invalid-token", "content-type": "application/json" },
    body: JSON.stringify(body),
  }));
  if (unauthenticated.status !== 401) {
    throw new Error(`INVALID_BEARER_TOKEN_NOT_REJECTED:${unauthenticated.status}`);
  }

  const denied = await handler(new Request(`${url}/functions/v1/research-device-gateway/sync/challenge`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify(body),
  }));
  const payload = await denied.json();
  if (denied.status !== 403 || payload.error !== "ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED") {
    throw new Error(`AUTHENTICATED_PERMISSION_DENIAL_MISMATCH:${denied.status}:${JSON.stringify(payload)}`);
  }

  const deviceId = crypto.randomUUID();
  const restHeaders = {
    apikey: serviceRoleKey,
    authorization: `Bearer ${serviceRoleKey}`,
    "content-type": "application/json",
    prefer: "return=minimal",
  };
  const deviceInsert = await fetch(`${url}/rest/v1/research_device_registrations`, {
    method: "POST",
    headers: restHeaders,
    body: JSON.stringify({ id: deviceId, user_id: session.user.id, status: "active", key_version: 2 }),
  });
  if (!deviceInsert.ok) {
    throw new Error(`SERVICE_ROLE_DEVICE_FIXTURE_INSERT_FAILED:${deviceInsert.status}:${await deviceInsert.text()}`);
  }
  const keyInsert = await fetch(`${url}/rest/v1/research_device_key_versions`, {
    method: "POST",
    headers: restHeaders,
    body: JSON.stringify([
      { device_registration_id: deviceId, user_id: session.user.id, key_version: 1, status: "retired" },
      { device_registration_id: deviceId, user_id: session.user.id, key_version: 2, status: "active" },
    ]),
  });
  if (!keyInsert.ok) {
    throw new Error(`SERVICE_ROLE_KEY_FIXTURE_INSERT_FAILED:${keyInsert.status}:${await keyInsert.text()}`);
  }

  const retirementRequest = () => handler(new Request(`${url}/functions/v1/research-device-gateway/key-rotation/retirement/verify`, {
    method: "POST",
    headers: { authorization: `Bearer ${session.access_token}`, "content-type": "application/json" },
    body: JSON.stringify({ device_id: deviceId, old_key_version: 1, successor_key_version: 2 }),
  }));
  const verifiedRetirement = await retirementRequest();
  const retirementReceipt = await verifiedRetirement.json();
  if (verifiedRetirement.status !== 200 || retirementReceipt.status !== "retired"
    || retirementReceipt.retired_key_version !== 1 || retirementReceipt.active_key_version !== 2) {
    throw new Error(`SERVICE_ROLE_RETIREMENT_READ_PATH_FAILED:${verifiedRetirement.status}:${JSON.stringify(retirementReceipt)}`);
  }

  const tamperResponse = await fetch(
    `${url}/rest/v1/research_device_key_versions?device_registration_id=eq.${deviceId}&user_id=eq.${session.user.id}&key_version=eq.1`,
    {
      method: "PATCH",
      headers: { ...restHeaders, prefer: "return=minimal" },
      body: JSON.stringify({ status: "active" }),
    },
  );
  if (!tamperResponse.ok) {
    throw new Error(`SERVICE_ROLE_KEY_STATE_UPDATE_FAILED:${tamperResponse.status}:${await tamperResponse.text()}`);
  }
  const blockedRetirement = await retirementRequest();
  const blockedPayload = await blockedRetirement.json();
  if (blockedRetirement.status !== 409 || blockedPayload.error !== "DEVICE_KEY_RETIREMENT_SERVER_STATE_INVALID") {
    throw new Error(`STALE_OLD_KEY_STATE_NOT_REJECTED:${blockedRetirement.status}:${JSON.stringify(blockedPayload)}`);
  }

  const userResponse = await fetch(`${url}/auth/v1/user`, {
    headers: { apikey: anonKey, authorization: `Bearer ${session.access_token}` },
  });
  if (!userResponse.ok) throw new Error(`LOCAL_AUTH_USER_ENDPOINT_FAILED:${userResponse.status}`);
  const authenticated = await userResponse.json();
  if (authenticated.id !== session.user.id) throw new Error("LOCAL_AUTH_USER_ID_MISMATCH");
});
