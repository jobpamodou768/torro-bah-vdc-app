import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const expectedSdk = "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.0";

for (const file of ["index.html", "preview/index.html"]) {
  test(`${file} pins the Supabase browser SDK to an exact version`, () => {
    const html = readFileSync(file, "utf8");
    assert.ok(html.includes(expectedSdk), `${file} must load ${expectedSdk}`);
    assert.doesNotMatch(
      html,
      /@supabase\/supabase-js@2(?:["'/?])/,
      `${file} must not use the floating major-version CDN alias`
    );
  });
}
