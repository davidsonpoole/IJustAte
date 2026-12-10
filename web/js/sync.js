// Pulls approved foods from ijustate-server into the local catalog.
//
// The server is asked only for foods changed since the last timestamp it
// sent. With no global foods (first visit, or a cleared catalog) it is asked
// for everything.

import { fetchCatalog } from './api.js';
import { applyCatalog, hasGlobalFoods, lastTimestamp } from './store.js';

let inFlight = null;

/** Safe to call often: overlapping calls share one request. */
export function sync() {
  inFlight ??= run().finally(() => { inFlight = null; });
  return inFlight;
}

async function run() {
  const since = hasGlobalFoods() ? lastTimestamp() : null;
  try {
    applyCatalog(await fetchCatalog(since));
  } catch (error) {
    console.warn('Catalog sync failed:', error.message);
  }
}
