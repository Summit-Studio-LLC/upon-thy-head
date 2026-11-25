import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  /* config options here */
  cacheComponents: true,
  partialPrefetching: true,
  env: {
    // Only an explicitly opted-in local build contains the route's fixture configuration.
    LINKS_PROOF_FIXTURES_BUILT: !process.env.VERCEL && !process.env.VERCEL_ENV && process.env.LINKS_LOCAL_PROOF_TEST === "1" ? "1" : "0",
  },
};

export default nextConfig;
