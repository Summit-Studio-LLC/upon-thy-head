import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  /* config options here */
  cacheComponents: true,
  partialPrefetching: true,
  // The landing pages, the shared page's scripts and styles, and /.well-known: never framed, never
  // sniffed as another type, and no address sent on to another site. The service (/api) and the
  // shared-link page (/b) set their own, stricter headers, so they are left to them.
  async headers() {
    return [
      {
        source: "/((?!api/|api$|b/|b$).*)",
        headers: [
          { key: "X-Content-Type-Options", value: "nosniff" },
          { key: "Referrer-Policy", value: "no-referrer" },
          { key: "X-Frame-Options", value: "DENY" },
        ],
      },
    ];
  },
  env: {
    // Only an explicitly opted-in local build contains the route's fixture configuration.
    LINKS_PROOF_FIXTURES_BUILT: !process.env.VERCEL && !process.env.VERCEL_ENV && process.env.LINKS_LOCAL_PROOF_TEST === "1" ? "1" : "0",
  },
};

export default nextConfig;
