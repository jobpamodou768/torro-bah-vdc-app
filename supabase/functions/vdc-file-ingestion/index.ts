import { createClient } from "https://esm.sh/@supabase/supabase-js@2.120.0";
import { createVdcFileIngestionHandler } from "../_shared/vdc-file-ingestion-handler.ts";

const handler = createVdcFileIngestionHandler({
  createClientImpl: createClient,
  envReader: (name: string) => Deno.env.get(name),
});

Deno.serve(handler);
