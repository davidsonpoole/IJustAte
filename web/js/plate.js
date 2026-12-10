// Snap Plate: send a photo for analysis, then let the user check each item
// before anything is logged.

import { analyzePlate } from './api.js';
import { openFoodChooser } from './picker.js';
import * as store from './store.js';
import {
  barButton, caloriesText, closeScreen, h, icon, macroRows, macroSummary, numberRow, pushScreen,
  replace, scale, screen, section, servingsText, stepper, toggleRow, total,
} from './ui.js';

// MARK: Drafts

// One food found in the photo, waiting for the user to confirm it. Either
// `matchId` is a catalog food and `servings` counts its servings, or it is
// null and saving creates a new food whose one serving is `estimate` (the
// portion in the photo).

function makeDraft(item) {
  const draft = {
    name: item.name,
    matchId: null,
    servings: 1,
    estimate: { cal: item.cal, car: item.car, pro: item.pro, fat: item.fat },
    portion: item.portion,
    confidence: ['high', 'medium', 'low'].includes(item.confidence) ? item.confidence : 'low',
    included: true,
  };
  const matched = item.food_id != null ? store.food(item.food_id) : null;
  const named = matched ? null : store.foodNamed(item.name);
  if (matched) {
    draft.matchId = matched.id;
    draft.servings = rounded(item.servings);
  } else if (named) {
    // The model didn't pick it, but the name is already in the catalog.
    draft.matchId = named.id;
    draft.servings = rounded(named.cal > 0 ? item.cal / named.cal : 1);
  }
  return draft;
}

const matchOf = (draft) => (draft.matchId != null ? store.food(draft.matchId) : null);
const isNew = (draft) => matchOf(draft) === null;
const draftMacros = (draft) => scale(matchOf(draft) ? store.macrosOf(matchOf(draft)) : draft.estimate, draft.servings);

/** Quarter servings, at least a quarter. */
function rounded(servings) {
  if (!Number.isFinite(servings) || servings <= 0) return 1;
  return Math.max(0.25, Math.round(servings * 4) / 4);
}

// MARK: Review

export function openPlateReview(file, day) {
  let phase = 'preparing'; // preparing, analyzing, failed, ready
  let failure = '';
  let drafts = [];
  let note = '';
  let jpeg = null;
  let previewURL = null;
  let controller = null;
  let closed = false;

  const photo = h('div', { class: 'plate-photo' });
  const content = h('div');
  const logButton = barButton('Log', logSelected, { bold: true });
  const el = screen({
    left: barButton('Cancel', closeScreen),
    title: 'Your Plate',
    right: logButton,
    body: [photo, content],
  });

  const selected = () => drafts.filter((d) => d.included);

  function render() {
    const count = selected().length;
    logButton.textContent = count > 1 ? `Log ${count}` : 'Log';
    logButton.disabled = phase !== 'ready' || count === 0
      || selected().some((d) => isNew(d) && !d.name.trim());

    switch (phase) {
      case 'preparing':
      case 'analyzing':
        replace(content, section(null, h('div', { class: 'row' },
          h('span', { class: 'spinner' }), h('span', { class: 'secondary grow' }, 'Looking at your plate…'))));
        break;
      case 'failed':
        replace(content, section(null, [
          h('div', { class: 'row' }, icon('warning', 'warn'), h('span', { class: 'grow' }, failure)),
          jpeg && h('button', { class: 'row action', onclick: analyze }, 'Try Again'),
        ]));
        break;
      case 'ready':
        replace(content, itemSections(), noteSection());
        break;
    }
  }

  function itemSections() {
    if (drafts.length === 0) {
      return section(null, h('div', { class: 'row secondary' }, 'No food found in this photo.'));
    }
    return [
      section(null, drafts.map(draftRow), 'Estimated from the photo. Tap an item to fix the food or the amount.'),
      section('Selected', h('div', { class: 'row block' }, macroSummary(total(selected().map(draftMacros))))),
    ];
  }

  function draftRow(draft) {
    const match = matchOf(draft);
    let detail = servingsText(draft.servings);
    if (!match) detail = draft.portion ? `New food · ${draft.portion}` : 'New food';
    return h('div', { class: `row draft${draft.included ? '' : ' excluded'}` },
      h('button', {
        class: 'include',
        'aria-label': draft.included ? 'Included' : 'Not included',
        'aria-pressed': String(draft.included),
        onclick: () => { draft.included = !draft.included; render(); },
      }, icon(draft.included ? 'check' : 'circle', draft.included ? 'tint large' : 'secondary large')),
      h('button', { class: 'draft-main', onclick: () => openDraftEditor(draft, render) },
        h('span', { class: 'stack grow' },
          h('span', null, match?.name ?? draft.name),
          h('span', { class: 'caption secondary' }, detail),
          draft.confidence === 'low' && h('span', { class: 'caption warn' }, icon('question'), 'Low confidence')),
        h('span', { class: 'secondary num' }, caloriesText(draftMacros(draft).cal)),
        icon('forward', 'chevron')));
  }

  function noteSection() {
    const lookAgain = h('button', { class: 'row action', onclick: analyze, disabled: !note.trim() }, 'Look Again');
    return section('Something off?', [
      h('div', { class: 'row' }, h('textarea', {
        rows: 2, placeholder: 'e.g. cooked in butter, 2 eggs not 1', value: note,
        oninput: (e) => { note = e.target.value; lookAgain.disabled = !note.trim(); },
      })),
      lookAgain,
    ], "Add what the photo doesn't show and it will be re-estimated.");
  }

  async function analyze() {
    phase = 'analyzing';
    render();
    controller?.abort();
    controller = new AbortController();
    try {
      const items = await analyzePlate(jpeg.base64, store.allFoods(), note, controller.signal);
      drafts = items.map(makeDraft);
      phase = 'ready';
    } catch (error) {
      if (controller.signal.aborted) return;
      failure = error.message;
      phase = 'failed';
    }
    render();
  }

  function logSelected() {
    for (const draft of selected()) {
      const food = matchOf(draft)
        ?? store.foodNamed(draft.name)
        // Photo estimates stay in this browser rather than going to the
        // server's approval queue.
        ?? store.createFood(draft.name, draft.estimate, false);
      store.log(food.id, draft.servings, day);
    }
    closeScreen();
  }

  render();
  pushScreen(el, () => {
    closed = true;
    controller?.abort();
    if (previewURL) URL.revokeObjectURL(previewURL);
  });

  prepareUpload(file).then((result) => {
    if (closed) return;
    if (!result) {
      failure = "Couldn't read that photo.";
      phase = 'failed';
      render();
      return;
    }
    jpeg = result;
    previewURL = URL.createObjectURL(result.blob);
    photo.append(h('img', { src: previewURL, alt: 'Your plate' }));
    analyze();
  });
}

// MARK: Editor

/** Fix one detected item: which food it is, how much, and for a new food, its name and numbers. */
function openDraftEditor(draft, onChange) {
  const body = h('div');
  const el = screen({ left: barButton('Plate', closeScreen, { iconName: 'back' }), title: '', body });

  function render() {
    const match = matchOf(draft);
    el.setTitle(match?.name ?? draft.name);
    replace(body,
      section(null, toggleRow('Include', draft.included, (v) => { draft.included = v; })),
      section(match ? 'Matched food' : 'New food', [
        match
          ? [
              h('div', { class: 'row' }, h('span', null, 'Food'), h('span', { class: 'secondary' }, match.name)),
              h('button', {
                class: 'row action',
                onclick: () => { draft.matchId = null; draft.servings = 1; render(); },
              }, 'Save as a New Food Instead'),
            ]
          : h('div', { class: 'row' }, h('input', {
              type: 'text', placeholder: 'Name', value: draft.name, autocapitalize: 'words',
              oninput: (e) => { draft.name = e.target.value; el.setTitle(draft.name); },
            })),
        h('button', {
          class: 'row action',
          onclick: () => openFoodChooser((food) => {
            if (isNew(draft) && food.cal > 0) draft.servings = rounded(draft.estimate.cal / food.cal);
            draft.matchId = food.id;
            render();
          }),
        }, 'Choose a Food from My List'),
      ], draft.portion ? `Looks like ${draft.portion}.` : null),
      section(null, stepper(draft.servings, {
        min: 0.25, max: 50, step: 0.25, label: servingsText,
        onChange: (v) => { draft.servings = v; render(); },
      })),
      match
        ? section('Total', macroRows(draftMacros(draft)))
        : section('One serving (the portion in the photo)', [
            estimateField('Calories', 'cal', 'cal'),
            estimateField('Carbs', 'car', 'g'),
            estimateField('Protein', 'pro', 'g'),
            estimateField('Fat', 'fat', 'g'),
          ]));
  }

  function estimateField(label, key, unit) {
    // Plain digits, not locale-formatted: "1,234" would read back as 1.234.
    return numberRow(label, unit, String(Math.round(draft.estimate[key] * 10) / 10), (text) => {
      const value = parseFloat(text.replace(',', '.'));
      draft.estimate[key] = Number.isFinite(value) && value >= 0 ? value : 0;
    });
  }

  render();
  pushScreen(el, onChange);
}

// MARK: Upload

/**
 * A JPEG small enough to upload quickly and still plenty for identifying
 * food: longest side 1280 px. Drawing to a canvas also bakes in the photo's
 * orientation. Resolves to { blob, base64 }, or null if the image can't be read.
 */
async function prepareUpload(file, maxDimension = 1280) {
  const url = URL.createObjectURL(file);
  try {
    const img = new Image();
    img.src = url;
    await img.decode();
    const longest = Math.max(img.naturalWidth, img.naturalHeight);
    if (!longest) return null;
    const factor = Math.min(1, maxDimension / longest);
    const canvas = document.createElement('canvas');
    canvas.width = Math.round(img.naturalWidth * factor);
    canvas.height = Math.round(img.naturalHeight * factor);
    canvas.getContext('2d').drawImage(img, 0, 0, canvas.width, canvas.height);
    const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.7));
    if (!blob) return null;
    const bytes = new Uint8Array(await blob.arrayBuffer());
    let binary = '';
    for (let i = 0; i < bytes.length; i += 0x8000) {
      binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
    }
    return { blob, base64: btoa(binary) };
  } catch {
    return null;
  } finally {
    URL.revokeObjectURL(url);
  }
}
