// Small DOM helpers, formatting, and the screen stack shared by every view.
//
// Everything is built with createElement and text nodes, never innerHTML with
// data, so food names from the server can't inject markup.

// MARK: DOM

const PROPS = new Set(['value', 'checked', 'disabled', 'hidden', 'textContent']);

export function h(tag, props, ...children) {
  const el = document.createElement(tag);
  for (const [key, value] of Object.entries(props ?? {})) {
    if (value == null || value === false) continue;
    if (key.startsWith('on')) el.addEventListener(key.slice(2).toLowerCase(), value);
    else if (key === 'class') el.className = value;
    else if (PROPS.has(key)) el[key] = value;
    else el.setAttribute(key, value === true ? '' : value);
  }
  append(el, children);
  return el;
}

function append(el, children) {
  for (const child of children) {
    if (child == null || child === false) continue;
    if (Array.isArray(child)) append(el, child);
    else el.append(child instanceof Node ? child : String(child));
  }
}

export function replace(el, ...children) {
  el.replaceChildren();
  append(el, children);
}

// Constant markup only.
const ICONS = {
  back: '<path d="M15 5l-7 7 7 7"/>',
  forward: '<path d="M9 5l7 7-7 7"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  camera: '<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>',
  photo: '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="8.5" cy="10" r="1.5"/><path d="M21 16l-5-5-9 8"/>',
  check: '<circle cx="12" cy="12" r="9" class="fill"/><path d="M8 12.5l2.5 2.5L16 9.5" class="on-fill"/>',
  circle: '<circle cx="12" cy="12" r="9"/>',
  addCircle: '<circle cx="12" cy="12" r="9" class="fill"/><path d="M12 8v8M8 12h8" class="on-fill"/>',
  trash: '<path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12"/>',
  warning: '<path d="M12 4l9 16H3z"/><path d="M12 10v4M12 17v.5"/>',
  question: '<circle cx="12" cy="12" r="9"/><path d="M9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-.6.3-1 .8-1 1.5v.5M12 17v.5"/>',
  fork: '<path d="M7 3v8a2 2 0 0 0 4 0V3M9 3v18M16 21V3c-2 1-3 4-3 7s1 4 3 4"/>',
};

export function icon(name, className = '') {
  const span = h('span', { class: `icon ${className}`, 'aria-hidden': 'true' });
  span.innerHTML = `<svg viewBox="0 0 24 24">${ICONS[name]}</svg>`;
  return span;
}

// MARK: Formatting

const whole = new Intl.NumberFormat(undefined, { maximumFractionDigits: 0 });
const oneDecimal = new Intl.NumberFormat(undefined, { maximumFractionDigits: 1 });
const twoDecimals = new Intl.NumberFormat(undefined, { maximumFractionDigits: 2 });

export const caloriesText = (value) => whole.format(value + 0);
/** 120, 1.5, 0.3: whole numbers without a decimal, otherwise one place. */
export const macroText = (value) => oneDecimal.format(value + 0);
/** "1 serving", "1.5 servings". */
export const servingsText = (value) => `${twoDecimals.format(value)} serving${value === 1 ? '' : 's'}`;

export const foodSummary = (food) =>
  `${caloriesText(food.cal)} cal · ${macroText(food.car)}C · ${macroText(food.pro)}P · ${macroText(food.fat)}F`;

/** Parses a number field. Blank is 0; negative or unreadable is null. */
export function parseNumber(text) {
  const trimmed = text.trim().replace(',', '.');
  if (trimmed === '') return 0;
  const value = Number(trimmed);
  return Number.isFinite(value) && value >= 0 ? value : null;
}

// MARK: Dates

export function startOfDay(date) {
  const day = new Date(date);
  day.setHours(0, 0, 0, 0);
  return day;
}

export function addDays(date, days) {
  const result = new Date(date);
  result.setDate(result.getDate() + days);
  return startOfDay(result);
}

/** Local calendar date, "2026-12-09". */
export function dayKey(date) {
  const pad = (n) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

export const isToday = (date) => dayKey(date) === dayKey(new Date());

/** "Today", "Yesterday", or a short date. */
export function dayTitle(date) {
  if (isToday(date)) return 'Today';
  if (dayKey(date) === dayKey(addDays(new Date(), -1))) return 'Yesterday';
  return date.toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric' });
}

// MARK: Macros

export const ZERO = Object.freeze({ cal: 0, car: 0, pro: 0, fat: 0 });

export const scale = (m, factor) =>
  ({ cal: m.cal * factor, car: m.car * factor, pro: m.pro * factor, fat: m.fat * factor });

export const total = (list) => list.reduce(
  (sum, m) => ({ cal: sum.cal + m.cal, car: sum.car + m.car, pro: sum.pro + m.pro, fat: sum.fat + m.fat }),
  { ...ZERO },
);

/** Calories, macro grams, and a bar showing where the calories come from. */
export function macroSummary(totals) {
  // 4, 4 and 9 calories per gram.
  const parts = [[totals.car * 4, 'carbs'], [totals.pro * 4, 'protein'], [totals.fat * 9, 'fat']];
  const sum = parts.reduce((s, [v]) => s + v, 0);
  const bar = h('div', { class: 'split-bar' },
    sum > 0
      ? parts.filter(([v]) => v > 0).map(([v, kind]) => h('span', { class: kind, style: `flex-grow: ${v / sum}` }))
      : h('span', { class: 'empty' }));

  const stat = (label, grams, kind) => h('div', { class: 'stat' },
    h('div', { class: 'stat-label' }, h('span', { class: `dot ${kind}` }), label),
    h('div', { class: 'stat-value' }, `${macroText(grams)} g`));

  return h('div', { class: 'summary' },
    h('div', { class: 'calories' }, h('strong', null, caloriesText(totals.cal)), h('span', null, 'calories')),
    bar,
    h('div', { class: 'stats' },
      stat('Carbs', totals.car, 'carbs'),
      stat('Protein', totals.pro, 'protein'),
      stat('Fat', totals.fat, 'fat')));
}

export function macroRows(m) {
  return [
    row('Calories', caloriesText(m.cal)),
    row('Carbs', `${macroText(m.car)} g`),
    row('Protein', `${macroText(m.pro)} g`),
    row('Fat', `${macroText(m.fat)} g`),
  ];
}

// MARK: Building blocks

export function section(header, rows, footer) {
  return h('section', { class: 'group' },
    header && h('h3', null, header),
    h('div', { class: 'card' }, rows),
    footer && h('p', { class: 'footer' }, footer));
}

export const row = (label, value) =>
  h('div', { class: 'row' }, h('span', null, label), h('span', { class: 'secondary num' }, value));

export function barButton(label, onclick, { bold = false, iconName, disabled = false } = {}) {
  return h('button', { class: `bar-button${bold ? ' bold' : ''}`, onclick, disabled, 'aria-label': iconName ? label : null },
    iconName ? icon(iconName) : label);
}

/** − value + with a fixed step. */
export function stepper(value, { min, max, step, onChange, label }) {
  const set = (v) => onChange(Math.min(max, Math.max(min, Math.round(v / step) * step)));
  return h('div', { class: 'row' },
    h('span', { class: 'num' }, label(value)),
    h('div', { class: 'stepper' },
      h('button', { onclick: () => set(value - step), disabled: value <= min, 'aria-label': 'Fewer' }, '−'),
      h('button', { onclick: () => set(value + step), disabled: value >= max, 'aria-label': 'More' }, '+')));
}

export function toggleRow(label, checked, onChange) {
  return h('label', { class: 'row toggle' },
    h('span', null, label),
    h('input', { type: 'checkbox', role: 'switch', checked, onchange: (e) => onChange(e.target.checked) }));
}

export function numberRow(label, unit, value, onInput) {
  return h('label', { class: 'row' },
    h('span', null, label),
    h('span', { class: 'number-field' },
      h('input', { type: 'text', inputmode: 'decimal', placeholder: '0', value, oninput: (e) => onInput(e.target.value) }),
      h('span', { class: 'secondary' }, unit)));
}

// MARK: Swipe to delete

const REVEAL = 88; // px the Delete button shows when a row is swiped open
let openRow = null; // only one row stays open at a time

/**
 * Wraps a list row so swiping it left reveals Delete, like iOS. A short swipe
 * leaves it open to tap Delete; a swipe past half the width deletes at once.
 * `onDelete` may return false (e.g. a cancelled confirm) to close it instead.
 */
export function swipeToDelete(content, onDelete, label = 'Delete') {
  const button = h('button', { class: 'swipe-delete', tabindex: '-1' }, label);
  content.classList.add('swipe-content');
  const wrap = h('div', { class: 'swipe' }, button, content);

  let start = null; // { x, y, offset }
  let offset = 0;
  let dragging = false;
  let suppressClick = false;

  let hideTimer = null;
  const moveTo = (x, animate) => {
    offset = x;
    content.classList.toggle('settling', animate);
    content.style.transform = x ? `translateX(${x}px)` : '';
    // The red layer only exists while the row is moved; at rest it would
    // fringe the card's rounded corners. Keep it until a close finishes.
    clearTimeout(hideTimer);
    if (x) wrap.classList.add('swiping');
    else if (animate) hideTimer = setTimeout(() => wrap.classList.remove('swiping'), 260);
    else wrap.classList.remove('swiping');
  };

  const close = () => {
    moveTo(0, true);
    if (openRow?.wrap === wrap) openRow = null;
  };

  const remove = () => {
    moveTo(-wrap.offsetWidth, true);
    // Let the slide-out play, then delete (which re-renders the list).
    setTimeout(() => { if (onDelete() === false) close(); }, 200);
  };

  content.addEventListener('pointerdown', (event) => {
    if (event.button !== 0) return;
    if (openRow && openRow.wrap !== wrap) openRow.close();
    start = { x: event.clientX, y: event.clientY, offset };
    dragging = false;
    suppressClick = false;
  });

  content.addEventListener('pointermove', (event) => {
    if (!start) return;
    const dx = event.clientX - start.x;
    const dy = event.clientY - start.y;
    if (!dragging) {
      if (Math.abs(dx) < 8 && Math.abs(dy) < 8) return;
      // Mostly vertical: it's a scroll, not a swipe.
      if (Math.abs(dy) > Math.abs(dx)) { start = null; return; }
      dragging = true;
      content.setPointerCapture(event.pointerId);
    }
    // Follow the finger leftwards; resist a little past the button.
    let x = Math.min(0, start.offset + dx);
    if (x < -REVEAL) x = -REVEAL + (x + REVEAL) * 0.9;
    moveTo(x, false);
  });

  const end = (event) => {
    if (!start) return;
    start = null;
    if (!dragging) {
      // A tap on an open row closes it rather than opening the row.
      if (offset !== 0) { suppressClick = true; close(); }
      return;
    }
    dragging = false;
    suppressClick = true;
    if (event.type === 'pointercancel') close();
    else if (-offset > wrap.offsetWidth / 2) remove();
    else if (-offset > REVEAL / 2) {
      moveTo(-REVEAL, true);
      openRow = { wrap, close };
    } else close();
  };
  content.addEventListener('pointerup', end);
  content.addEventListener('pointercancel', end);

  // Swallow the click that ends a drag, so it doesn't also open the row.
  content.addEventListener('click', (event) => {
    if (!suppressClick) return;
    suppressClick = false;
    event.preventDefault();
    event.stopPropagation();
  }, true);

  button.addEventListener('click', remove);
  return wrap;
}

// MARK: Screens

// Screens stack over the home view like iOS sheets. Each one pushes a history
// entry, so the browser's back gesture closes the top one.

const stack = [];

/** Builds a full-screen panel: a bar with left/title/right, then a scrolling body. */
export function screen({ left, title, right, body, footer }) {
  const titleEl = h('h2', null, title);
  const el = h('div', { class: 'screen', role: 'dialog', 'aria-modal': 'true' },
    h('header', { class: 'bar' },
      h('div', { class: 'bar-side' }, left),
      titleEl,
      h('div', { class: 'bar-side end' }, right)),
    h('div', { class: 'scroll' }, body),
    footer);
  el.setTitle = (text) => { titleEl.textContent = text; };
  return el;
}

export function pushScreen(el, onClose) {
  stack.push({ el, onClose });
  document.getElementById('screens').append(el);
  history.pushState({ depth: stack.length }, '');
  requestAnimationFrame(() => el.classList.add('shown'));
  document.body.classList.add('covered');
}

export function closeScreen() {
  history.back();
}

window.addEventListener('popstate', (event) => {
  const depth = event.state?.depth ?? 0;
  while (stack.length > depth) {
    const { el, onClose } = stack.pop();
    onClose?.();
    el.classList.remove('shown');
    el.addEventListener('transitionend', () => el.remove(), { once: true });
    setTimeout(() => el.remove(), 400);
  }
  if (stack.length === 0) document.body.classList.remove('covered');
});

/** A short confirmation at the bottom of a screen. */
export function toast(container, text) {
  container.querySelector('.toast')?.remove();
  const el = h('div', { class: 'toast', role: 'status' }, icon('check'), text);
  container.append(el);
  setTimeout(() => el.classList.add('gone'), 1500);
  setTimeout(() => el.remove(), 1800);
}
