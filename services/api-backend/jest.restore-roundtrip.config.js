import base from './jest.config.js';

/**
 * Backup -> verify -> restore round trip against a real Postgres (#1122).
 * Needs a throwaway Postgres server plus pg_dump and psql, so it is excluded
 * from the default configs (see jest.config.js) and run only by
 * `npm run test:restore-roundtrip` and the "Backup restore round trip" workflow.
 */
export default {
  ...base,
  collectCoverage: false,
  bail: 0,
  testMatch: ['**/test/api-backend/backup-restore-roundtrip-1122.test.js'],
  // Keep the base ignore list (live-infra suites) but allow this one file.
  testPathIgnorePatterns: base.testPathIgnorePatterns.filter(
    (p) => !p.includes('backup-restore-roundtrip'),
  ),
  testTimeout: 120000,
};
