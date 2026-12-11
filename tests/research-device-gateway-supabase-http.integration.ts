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

  const userResponse = await fetch(`${url}/auth/v1/user`, {
    headers: { apikey: anonKey, authorization: `Bearer ${session.access_token}` },
  });
  if (!userResponse.ok) throw new Error(`LOCAL_AUTH_USER_ENDPOINT_FAILED:${userResponse.status}`);
  const authenticated = await userResponse.json();
  if (authenticated.id !== session.user.id) throw new Error("LOCAL_AUTH_USER_ID_MISMATCH");
});
