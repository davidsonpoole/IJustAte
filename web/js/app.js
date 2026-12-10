// Home: one day's totals and entries, with Snap Plate and Add Food.

import { openFoodPicker } from './picker.js';
import { openPlateReview } from './plate.js';
import * as store from './store.js';
import { sync } from './sync.js';
import {
  addDays, barButton, caloriesText, closeScreen, dayTitle, h, icon, isToday, macroRows,
  macroSummary, pushScreen, replace, screen, section, servingsText, startOfDay, stepper, swipeToDelete,
} from './ui.js';

let day = startOfDay(new Date());

const header = document.getElementById('home-bar');
const content = document.getElementById('home-content');

function render() {
  document.title = `${dayTitle(day)} · IJustAte`;
  replace(header,
    h('div', { class: 'bar-side' }, !isToday(day) && barButton('Today', () => show(new Date()))),
    h('h1', null, dayTitle(day)),
    h('div', { class: 'bar-side end' },
      barButton('Previous Day', () => show(addDays(day, -1)), { iconName: 'back' }),
      barButton('Next Day', () => show(addDays(day, 1)), { iconName: 'forward', disabled: isToday(day) })));

  const entries = store.entries(day);
  replace(content,
    section(null, h('div', { class: 'row block' }, macroSummary(store.totals(day)))),
    entries.length === 0
      ? h('div', { class: 'empty-state' },
          icon('fork', 'huge'),
          h('h3', null, 'Nothing logged'),
          h('p', null, 'Snap a photo of your plate or add a food.'))
      : section('Logged', entries.map(entryRow)));
}

function entryRow(entry) {
  return swipeToDelete(h('button', { class: 'row', onclick: () => openEntry(entry.id) },
    h('span', { class: 'stack grow' },
      h('span', null, store.entryName(entry)),
      entry.servings !== 1 && h('span', { class: 'caption secondary' }, servingsText(entry.servings))),
    h('span', { class: 'secondary num' }, caloriesText(store.entryMacros(entry).cal)),
    icon('forward', 'chevron')),
  () => store.deleteEntry(entry.id));
}

function show(date) {
  day = startOfDay(date);
  render();
}

/** One logged food: change the servings, see the numbers, or remove it. */
function openEntry(id) {
  const body = h('div');
  const el = screen({ left: barButton('Back', closeScreen, { iconName: 'back' }), title: '', body });

  function renderEntry() {
    const entry = store.entry(id);
    if (!entry) return; // Removed, possibly in another tab.
    const food = store.food(entry.foodId);
    el.setTitle(store.entryName(entry));
    replace(body,
      section(null, stepper(entry.servings, {
        min: 0.25, max: 50, step: 0.25, label: servingsText,
        onChange: (v) => store.setServings(id, v),
      })),
      section('This entry', macroRows(store.entryMacros(entry))),
      food && entry.servings !== 1 && section('Per serving', macroRows(store.macrosOf(food))),
      section(null, h('button', {
        class: 'row action destructive',
        onclick: () => { store.deleteEntry(id); closeScreen(); },
      }, 'Remove from Log')));
  }

  renderEntry();
  pushScreen(el, store.subscribe(renderEntry));
}

// MARK: Actions

const camera = document.getElementById('camera-input');
const library = document.getElementById('library-input');

for (const input of [camera, library]) {
  input.addEventListener('change', () => {
    const file = input.files?.[0];
    input.value = '';
    if (file) openPlateReview(file, day);
  });
}

document.getElementById('snap').addEventListener('click', () => camera.click());
document.getElementById('library').addEventListener('click', () => library.click());
document.getElementById('add-food').addEventListener('click', () => openFoodPicker(day));

// MARK: Lifecycle

store.subscribe(render);
render();
sync();

let wasToday = true;
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'hidden') {
    wasToday = isToday(day);
    return;
  }
  // Left open on today overnight: follow the date.
  if (wasToday && !isToday(day)) show(new Date());
  sync();
});

// Ask the browser not to evict the log under storage pressure. Granted
// automatically to installed web apps in most browsers.
navigator.storage?.persist?.();
