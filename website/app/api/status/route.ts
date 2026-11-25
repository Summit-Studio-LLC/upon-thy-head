import { status } from "../../../lib/links/service.ts";
import { authorized, deps, respond } from "../b/http.ts";

/**
 * For the owner: today's and yesterday's totals, allowance used, and counts (links made with and
 * without proof, proofs that verified and that failed). Needs "Authorization: Bearer <secret>", where
 * the secret is STATUS_SECRET if that is set, otherwise CRON_SECRET. Without CRON_SECRET this
 * endpoint is closed, even when a separate status secret was set.
 */
export async function GET(request: Request) {
  const cronSecret = process.env.CRON_SECRET;
  if (!cronSecret || !authorized(request, process.env.STATUS_SECRET || cronSecret)) return respond({ status: 401, json: { error: "no_token" } });
  return respond(await status(deps()));
}
