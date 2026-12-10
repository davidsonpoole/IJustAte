// Adding food by hand: the picker, the new-food form, and a plain chooser
// used by the plate review.

import * as store from './store.js';
import {
  barButton, closeScreen, dayTitle, foodSummary, h, icon, isToday, numberRow, parseNumber,
  pushScreen, replace, screen, section, swipeToDelete, toast, toggleRow, caloriesText,
} from './ui.js';

/** Search the catalog and tap foods to log them. Stays open so a whole meal can be added in one go. */
export function openFoodPicker(day) {
  let search = '';
  const list = h('div');
  const searchField = h('input', {
    type: 'search', placeholder: 'Search foods', autocomplete: 'off', enterkeyhint: 'search',
    oninput: (e) => { search = e.target.value; render(); },
  });

  const el = screen({
    left: barButton('Done', closeScreen),
    title: isToday(day) ? 'Add Food' : `Add to ${dayTitle(day)}`,
    right: barButton('New Food', () => openNewFood(search, day), { iconName: 'plus' }),
    body: [h('div', { class: 'search' }, searchField), list],
  });

  function render() {
    const query = search.trim();
    if (query) {
      const results = store.searchFoods(query);
      replace(list,
        results.length > 0 && section(null, results.map(foodRow)),
        section(null, h('button', { class: 'row action', onclick: () => openNewFood(search, day) },
          icon('addCircle', 'tint'), `Create “${query}”`)));
      return;
    }
    const recent = store.recentFoods(8);
    const foods = store.allFoods();
    const mine = foods.filter((f) => f.local);
    const catalog = foods.filter((f) => !f.local);
    replace(list,
      recent.length > 0 && section('Recent', recent.map(foodRow)),
      mine.length > 0 && section('My Foods', mine.map(foodRow)),
      section('Catalog', catalog.length
        ? catalog.map(foodRow)
        : h('div', { class: 'row secondary' }, 'No catalog yet. It loads from your server when it can be reached.')));
  }

  function foodRow(food) {
    const row = h('div', { class: 'row food-row' },
      h('button', {
        class: 'food-main',
        onclick: () => {
          store.log(food.id, 1, day);
          toast(el, `Added ${food.name}`);
          navigator.vibrate?.(10);
        },
      },
      h('span', { class: 'stack' },
        h('span', null, food.name),
        h('span', { class: 'caption secondary num' }, foodSummary(food))),
      icon('addCircle', 'tint large')));
    // Only foods you created can be deleted; catalog foods belong to the server.
    return food.local ? swipeToDelete(row, () => confirmDelete(food)) : row;
  }

  /** Returns false if cancelled, so the row swings back. */
  function confirmDelete(food) {
    const count = store.timesLogged(food.id);
    const warning = count > 0 ? `\n\nIt's in your log ${count} time${count === 1 ? '' : 's'}. Those entries will be removed too.` : '';
    if (!confirm(`Delete ${food.name}?${warning}`)) return false;
    store.deleteFood(food.id);
    return true;
  }

  render();
  const unsubscribe = store.subscribe(render);
  pushScreen(el, unsubscribe);
}

/** Add a food to the catalog, and usually log it at the same time. */
export function openNewFood(initialName, day) {
  const form = { name: initialName.trim(), cal: '', car: '', pro: '', fat: '', logNow: true, share: true };
  const saveButton = barButton('Save', save, { bold: true });

  /** null until the form is valid: a name, calories, and no negative or unreadable numbers. Blank macros count as 0. */
  function macros() {
    if (!form.name.trim() || !form.cal.trim()) return null;
    const values = ['cal', 'car', 'pro', 'fat'].map((k) => parseNumber(form[k]));
    if (values.includes(null)) return null;
    const [cal, car, pro, fat] = values;
    return { cal, car, pro, fat };
  }

  const update = () => { saveButton.disabled = macros() === null; };
  const nameField = h('input', {
    type: 'text', placeholder: 'Name', value: form.name, autocapitalize: 'words', enterkeyhint: 'next',
    oninput: (e) => { form.name = e.target.value; update(); },
  });
  const field = (label, key, unit) => numberRow(label, unit, form[key], (v) => { form[key] = v; update(); });
  const dayLabel = isToday(day) ? "today's" : `${dayTitle(day)}'s`;

  const el = screen({
    left: barButton('Cancel', closeScreen),
    title: 'New Food',
    right: saveButton,
    body: [
      section(null, h('div', { class: 'row' }, nameField)),
      section('Per serving', [
        field('Calories', 'cal', 'cal'),
        field('Carbs', 'car', 'g'),
        field('Protein', 'pro', 'g'),
        field('Fat', 'fat', 'g'),
      ]),
      section(null, [
        toggleRow(`Add to ${dayLabel} log`, form.logNow, (v) => { form.logNow = v; }),
        toggleRow('Share with the catalog', form.share, (v) => { form.share = v; }),
      ], 'Shared foods go to your server for approval, then appear in the catalog on every device.'),
    ],
  });

  function save() {
    const m = macros();
    if (!m) return;
    const food = store.createFood(form.name, m, form.share);
    if (form.logNow) store.log(food.id, 1, day);
    closeScreen();
  }

  update();
  pushScreen(el);
  (form.name ? el.querySelector('input[inputmode=decimal]') : nameField).focus();
}

/** Pick any catalog food. */
export function openFoodChooser(onChoose) {
  let search = '';
  const list = h('div');
  const searchField = h('input', {
    type: 'search', placeholder: 'Search', autocomplete: 'off',
    oninput: (e) => { search = e.target.value; render(); },
  });

  function render() {
    const foods = search.trim() ? store.searchFoods(search) : store.allFoods();
    replace(list, section(null, foods.map((food) => h('button', {
      class: 'row',
      onclick: () => { onChoose(food); closeScreen(); },
    }, h('span', null, food.name), h('span', { class: 'secondary num' }, `${caloriesText(food.cal)} cal`)))));
  }

  render();
  pushScreen(screen({
    left: barButton('Cancel', closeScreen),
    title: 'Choose Food',
    body: [h('div', { class: 'search' }, searchField), list],
  }));
}
