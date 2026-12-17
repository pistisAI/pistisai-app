export default {
  testEnvironment: "node",
  testMatch: ["**/test/**/*.test.js"],
  transform: {},
  moduleNameMapper: {
    "^(\\.{1,2}/.*)\\.js$": "$1",
    "^jwks-rsa$": "<rootDir>/test/mocks/jwks-rsa.cjs",
  },
  modulePathIgnorePatterns: [
    "/\\.kilo/",
  ],
  coverageThreshold: {
    global: process.env.CI
      ? { branches: 0, functions: 0, lines: 0, statements: 0 }
      : { branches: 70, functions: 70, lines: 70, statements: 70 },
  },
  collectCoverageFrom: [
    "services/**/*.js",
    "!services/**/node_modules/**",
    "!**/dist/**",
    "!**/.kilo/**",
  ],
  coveragePathIgnorePatterns: ["/node_modules/", "/dist/", "/\\.kilo/"],
  testPathIgnorePatterns: [
    "/node_modules/",
    "/dist/",
    "/\\.kilo/",
    // test/backend/auth.test.js stays in the suite: it asserts the Auth0 handler is quarantined.
    "tunnel-lifecycle\\.test\\.js$",
    "tunnel-health-tracking\\.test\\.js$",
    "tunnel-properties\\.test\\.js$",
    "tunnel-sharing\\.test\\.js$",
    "tunnel-usage\\.test\\.js$",
    "tunnel-webhooks\\.test\\.js$",
    "proxy-usage\\.test\\.js$",
    "bridge-polling-routes\\.test\\.js$",
    "cloudflare-dns-resolution\\.test\\.js$",
    // jwks-rsa → jose ESM incompatibility with Node 22 (needs v24.9+)
    "api-keys\\.test\\.js$",
    "error-recovery-integration\\.test\\.js$",
    "sandbox-routes\\.test\\.js$",
    "-properties\\.test\\.js$",
    "-integration\\.test\\.js$",
    "end-to-end-deployment-verification\\.test\\.js$",
    "deployment-sequencing\\.test\\.js$",
    "deployment-rollback-on-failure\\.test\\.js$",
    "direct-deployment-triggering\\.test\\.js$",
    "infrastructure-recreation\\.test\\.js$",
    "eks-cluster-configuration\\.test\\.js$",
    "kubernetes-deployment-idempotency\\.test\\.js$",
    "cost-optimization-properties\\.test\\.js$",
    "metrics-consistency-properties\\.test\\.js$",
    "health-check-verification-properties\\.test\\.js$",
    "api-documentation-properties\\.test\\.js$",
    "database-transaction-properties\\.test\\.js$",
    "dns-resolution-consistency\\.test\\.js$",
    "image-tag-consistency\\.test\\.js$",
    "rate-limiting-properties\\.test\\.js$",
    "proxy-health-properties\\.test\\.js$",
    "cloudwatch-metrics-collection\\.test\\.js$",
    "environment-configuration\\.test\\.js$",
    // #1122: needs a real Postgres; run via services/api-backend
    // `npm run test:restore-roundtrip` only.
    "backup-restore-roundtrip-1122\\.test\\.js$",
    "/test/archive/",
    // tailscale-relay tests use node:test and run via `npm test` in that service;
    // Jest would report them as suites with no tests.
    "/services/tailscale-relay/test/",
  ],
};
