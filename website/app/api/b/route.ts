import { after } from "next/server";
import { create, LIMITS, MAX_CREATE_JSON, mediaType } from "../../../lib/links/service.ts";
import { bodyOf, clientOf, deps, respond } from "./http.ts";

/**
 * Create: the phone sends the locked bytes and gets back the id, the expiry and the stop token.
 * New clients send per-request proof in a JSON envelope.
 */
export async function POST(request: Request) {
  const contentType = request.headers.get("content-type");
  const cap = mediaType(contentType) === "application/json" ? MAX_CREATE_JSON : LIMITS.maxBytes;
  return respond(
    await create(deps(after), {
      contentType,
      body: () => bodyOf(request, cap),
      client: clientOf(request),
      pass: request.headers.get("blessing-pass"),
    }),
  );
}
