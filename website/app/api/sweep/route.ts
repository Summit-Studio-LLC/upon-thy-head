import { sweep } from "../../../lib/links/service.ts";
import { authorized, deps, respond } from "../b/http.ts";

/**
 * The scheduled clean-up (vercel.json runs it once a day). Vercel sends
 * "Authorization: Bearer <CRON_SECRET>"; without that secret set, nobody can run it.
 */
export async function GET(request: Request) {
  if (!authorized(request, process.env.CRON_SECRET)) return respond({ status: 401, json: { error: "no_token" } });
  return respond(await sweep(deps()));
}
