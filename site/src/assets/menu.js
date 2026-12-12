// The hero and the full demo both show a single app menu at a time.
function sampleMenu(list, choose) {
  let hoverTimer;
  function expand(row, open) {
    clearTimeout(hoverTimer);
    list.querySelector('[aria-expanded="true"]')?.setAttribute('aria-expanded', 'false');
    row.setAttribute('aria-expanded', String(open));
  }

  // Inline menus would move the next row out from under the pointer.
  function hoverOpens(row, event) {
    return event.pointerType === 'mouse' && getComputedStyle(row.nextElementSibling).position === 'absolute';
  }

  list.addEventListener('pointerover', event => {
    const row = event.target.closest('.ni[aria-controls]');
    // Give the pointer time to cross a neighboring row on its way to a command.
    clearTimeout(hoverTimer);
    if (row && hoverOpens(row, event) && !list.querySelector('.sub-row:focus-visible')) {
      hoverTimer = setTimeout(() => {
        if (row.matches(':hover')) expand(row, true);
      }, 180);
    }
  });
  list.addEventListener('click', event => {
    const group = event.target.closest('.has-sub');
    if (!group) return;
    const row = group.querySelector('.ni');
    const action = event.target.closest('button.sub-row');
    if (action) {
      choose(row, action.textContent);
      expand(row, false);
      row.focus({preventScroll: true});
    } else if (row.contains(event.target)) {
      expand(row, row.getAttribute('aria-expanded') !== 'true' || hoverOpens(row, event));
    }
  });
  list.addEventListener('keydown', event => {
    const group = event.target.closest('.has-sub');
    if (!group) return;
    const row = group.querySelector('.ni');
    if (event.key === 'Escape') {
      expand(row, false);
      row.focus();
    } else if (['ArrowLeft', 'ArrowRight'].includes(event.key)) {
      event.preventDefault();
      expand(row, true);
      group.querySelector('button.sub-row').focus();
    }
  });
}
