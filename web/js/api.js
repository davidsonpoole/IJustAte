// Calls to ijustate-server, which serves this page, so every path is
// same-origin and there is no server address to configure.

export class ServerError extends Error {}

const SHORT = 15_000;
/** Plate analysis asks Claude and takes several seconds. */
const LONG = 90_000;

/** Approved foods changed since `since` (all of them when null). */
export function fetchCatalog(since) {
  const query = since ? `?time=${encodeURIComponent(since)}` : '';
  return send(`/foods/api/foods/${query}`, { timeout: SHORT });
}

/**
 * Offers a food to the shared catalog. It waits for approval in the admin,
 * so failure only means the food stays local.
 */
export async function submitFood(food) {
  const { id, name, cal, car, pro, fat } = food;
  try {
    await send('/foods/api/foods/', { body: { id, name, cal, car, pro, fat }, timeout: SHORT });
  } catch (error) {
    console.warn(`Couldn't submit ${name} to the server:`, error.message);
  }
}

/**
 * Sends a plate photo and the catalog to the server, which asks Claude what
 * is on the plate. Resolves to the items found.
 */
export async function analyzePlate(jpegBase64, catalog, note, signal) {
  const foods = catalog.map(({ id, name, cal, car, pro, fat }) => ({ id, name, cal, car, pro, fat }));
  const response = await send('/foods/api/analyze/', {
    body: { image: jpegBase64, foods, note: note ?? '' },
    timeout: LONG,
    signal,
  });
  return response.items;
}

async function send(path, { body, timeout, signal }) {
  const timer = AbortSignal.timeout(timeout);
  let response;
  try {
    response = await fetch(path, {
      method: body ? 'POST' : 'GET',
      headers: body ? { 'Content-Type': 'application/json' } : {},
      body: body ? JSON.stringify(body) : undefined,
      // The API needs no session. Leaving out the admin's session cookie also
      // keeps DRF from demanding a CSRF token when you're logged in there.
      credentials: 'omit',
      signal: signal && AbortSignal.any ? AbortSignal.any([signal, timer]) : timer,
    });
  } catch (error) {
    if (signal?.aborted) throw error;
    if (timer.aborted) throw new ServerError('The server took too long to answer.');
    throw new ServerError("Couldn't reach the server. Is Tailscale connected?");
  }

  if (!response.ok) {
    // foods/vision.py errors are {"error": ...}; DRF's (throttling etc.) are {"detail": ...}.
    const data = await response.json().catch(() => null);
    throw new ServerError(data?.error ?? data?.detail ?? `The server returned an error (${response.status}).`);
  }
  return response.json();
}
