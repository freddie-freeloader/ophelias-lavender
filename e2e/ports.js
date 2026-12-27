// Each lane of the browser tests has servers of its own, so lanes can run side by side.
const lane = 10 * Number(process.env.E2E_LANE ?? 0);

module.exports = { garden: 8047 + lane, jmap: 8048 + lane, offline: 8049 + lane, signIn: 8051 + lane };
