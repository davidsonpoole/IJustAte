// The food database: the catalog and the log, kept in this browser's
// localStorage. Every write goes through here, whether it comes from a screen,
// a photo, or a catalog sync, and every write notifies subscribers.
//
// Foods are { id, name, cal, car, pro, fat, local }, macros per serving.
// `local` foods were created here; the rest are synced from ijustate-server,
// keyed by the server's id.
//
// Entries are { id, foodId, servings, day, timestamp }: `day` is the local
// calendar date ("2026-12-09") the entry belongs to.

import { submitFood } from './api.js';
import { dayKey, isToday, scale, total, ZERO } from './ui.js';

const KEY = 'ijustate.v1';
/** Local foods get ids from here up, clear of the server's ids. */
const FIRST_LOCAL_ID = 10_000;

let state = load();
let byId = null;
const listeners = new Set();

function load() {
  try {
    const saved = JSON.parse(localStorage.getItem(KEY));
    if (saved && Array.isArray(saved.foods) && Array.isArray(saved.entries)) return saved;
  } catch {
    // Unreadable: start over rather than fail to open.
  }
  return { foods: [], entries: [], lastTimestamp: null };
}

function save() {
  byId = null;
  try {
    localStorage.setItem(KEY, JSON.stringify(state));
  } catch (error) {
    console.error('Saving failed', error);
    alert("Couldn't save: this browser's storage is full or unavailable.");
  }
  listeners.forEach((listener) => listener());
}

export function subscribe(listener) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

// Another tab wrote: pick up its state.
window.addEventListener('storage', (event) => {
  if (event.key !== KEY) return;
  state = load();
  byId = null;
  listeners.forEach((listener) => listener());
});

// MARK: Reading

export function food(id) {
  byId ??= new Map(state.foods.map((f) => [f.id, f]));
  return byId.get(id) ?? null;
}

const nameOrder = new Intl.Collator(undefined, { sensitivity: 'base' });

export function allFoods() {
  return [...state.foods].sort((a, b) => nameOrder.compare(a.name, b.name));
}

export const macrosOf = (f) => ({ cal: f.cal, car: f.car, pro: f.pro, fat: f.fat });

export function entryMacros(entry) {
  const f = food(entry.foodId);
  return f ? scale(macrosOf(f), entry.servings) : ZERO;
}

export const entryName = (entry) => food(entry.foodId)?.name ?? 'Deleted food';

export function entry(id) {
  return state.entries.find((e) => e.id === id) ?? null;
}

export function entries(day) {
  const key = dayKey(day);
  return state.entries.filter((e) => e.day === key).sort((a, b) => a.timestamp - b.timestamp);
}

export const totals = (day) => total(entries(day).map(entryMacros));

export function timesLogged(foodId) {
  return state.entries.reduce((n, e) => n + (e.foodId === foodId), 0);
}

/** Foods logged most recently first, one row per food. */
export function recentFoods(limit) {
  const recent = [...state.entries].sort((a, b) => b.timestamp - a.timestamp).slice(0, 200);
  const seen = new Set();
  const foods = [];
  for (const e of recent) {
    const f = food(e.foodId);
    if (!f || seen.has(f.id)) continue;
    seen.add(f.id);
    foods.push(f);
    if (foods.length === limit) break;
  }
  return foods;
}

/** Catalog search, best match first. Tolerates "a banana", "bananas", and different casing. */
export function searchFoods(text) {
  const query = normalized(text);
  if (!query) return [];
  const counts = new Map();
  for (const e of state.entries) counts.set(e.foodId, (counts.get(e.foodId) ?? 0) + 1);
  return state.foods
    .map((f) => {
      const name = normalized(f.name);
      let rank = null;
      if (name === query) rank = 0;
      else if (name.startsWith(query)) rank = 1;
      else if (name.includes(query)) rank = 2;
      else if (query.includes(name)) rank = 3;
      return [f, rank];
    })
    .filter(([, rank]) => rank !== null)
    .sort(([a, ra], [b, rb]) => ra - rb || (counts.get(b.id) ?? 0) - (counts.get(a.id) ?? 0))
    .map(([f]) => f);
}

/** The catalog food with this name, ignoring case, articles and plurals. */
export function foodNamed(name) {
  const target = normalized(name);
  return state.foods.find((f) => normalized(f.name) === target) ?? null;
}

export function normalized(text) {
  const words = text
    .normalize('NFD').replace(/\p{M}/gu, '')
    .toLowerCase()
    .split(/[^\p{L}\p{N}]+/u)
    .filter(Boolean);
  if (words.length > 1 && ['a', 'an', 'some', 'the', 'my'].includes(words[0])) words.shift();
  let last = words.at(-1);
  if (last && last.length > 3) {
    if (last.endsWith('ies')) last = `${last.slice(0, -3)}y`;
    else if (['ches', 'shes', 'toes', 'sses'].some((s) => last.endsWith(s))) last = last.slice(0, -2);
    else if (last.endsWith('s') && !last.endsWith('ss')) last = last.slice(0, -1);
    words[words.length - 1] = last;
  }
  return words.join(' ');
}

// MARK: Logging

export function clampServings(servings) {
  if (!Number.isFinite(servings) || servings <= 0) return 1;
  return Math.min(servings, 50);
}

export function log(foodId, servings = 1, day = new Date()) {
  // Today: now. A past day: noon, so it sorts sensibly and stays in that day.
  const noon = new Date(day);
  noon.setHours(12, 0, 0, 0);
  const e = {
    id: crypto.randomUUID(),
    foodId,
    servings: clampServings(servings),
    day: dayKey(day),
    timestamp: isToday(day) ? Date.now() : noon.getTime(),
  };
  state.entries.push(e);
  save();
  return e;
}

export function setServings(entryId, servings) {
  const e = entry(entryId);
  if (!e) return;
  e.servings = clampServings(servings);
  save();
}

export function deleteEntry(entryId) {
  state.entries = state.entries.filter((e) => e.id !== entryId);
  save();
}

// MARK: Catalog

export function createFood(name, macros, submitToServer) {
  const f = { id: nextLocalID(), name: name.trim(), ...macros, local: true };
  state.foods.push(f);
  save();
  if (submitToServer) submitFood(f);
  return f;
}

/** Local foods only. Their log entries go with them. */
export function deleteFood(id) {
  const f = food(id);
  if (!f?.local) return;
  state.foods = state.foods.filter((x) => x.id !== id);
  state.entries = state.entries.filter((e) => e.foodId !== id);
  save();
}

function nextLocalID() {
  const highest = state.foods.reduce((max, f) => Math.max(max, f.id), 0);
  return Math.max(FIRST_LOCAL_ID, highest + 1);
}

export const hasGlobalFoods = () => state.foods.some((f) => !f.local);
export const lastTimestamp = () => state.lastTimestamp;

/**
 * Merges a catalog response from the server. A `reset` holds the whole
 * catalog: global foods missing from it are removed, unless they appear in a
 * log, in which case they stay so the history keeps its numbers.
 */
export function applyCatalog(update) {
  for (const incoming of update.foods) upsert(incoming);
  // An empty reset would wipe the catalog with nothing to replace it.
  if (update.reset && update.foods.length > 0) {
    const keep = new Set(update.foods.map((f) => f.id));
    const logged = new Set(state.entries.map((e) => e.foodId));
    state.foods = state.foods.filter((f) => f.local || keep.has(f.id) || logged.has(f.id));
  }
  state.lastTimestamp = update.timestamp;
  save();
}

function upsert(incoming) {
  let existing = state.foods.find((f) => f.id === incoming.id);

  // Local ids start at 10,000. If the server's ids ever reach that range,
  // move the local food aside rather than overwrite it.
  if (existing?.local) {
    byId = null;
    const newId = nextLocalID();
    for (const e of state.entries) if (e.foodId === existing.id) e.foodId = newId;
    existing.id = newId;
    existing = null;
  }

  const global = existing ?? { id: incoming.id };
  if (!existing) state.foods.push(global);
  Object.assign(global, {
    name: incoming.name,
    cal: incoming.cal, car: incoming.car, pro: incoming.pro, fat: incoming.fat,
    local: false,
  });

  // A local food with the same name was approved on the server: point its log
  // entries at the global copy and drop the local one.
  const name = incoming.name.toLowerCase();
  const duplicates = state.foods.filter((f) => f.local && f.name.toLowerCase() === name);
  if (duplicates.length) {
    const ids = new Set(duplicates.map((f) => f.id));
    for (const e of state.entries) if (ids.has(e.foodId)) e.foodId = global.id;
    state.foods = state.foods.filter((f) => !ids.has(f.id));
  }
  byId = null;
}
