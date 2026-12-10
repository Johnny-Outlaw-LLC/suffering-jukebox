import { test } from 'node:test';
import assert from 'node:assert/strict';
import { dashboardHtml } from './_load.mjs';

test('mobile playlist browsing gives albums a readable three-column layout', () => {
  // A fixed height, not a cap, since 69996a6: results keep their size while a search runs.
  assert.match(dashboardHtml, /#admOverlay \.plb-results \{ height:min\(52dvh,560px\); max-height:none;/);
  assert.match(dashboardHtml, /grid-template-areas:"art info caret" "art views caret" "art add caret"/);
  assert.match(dashboardHtml, /#admOverlay \.list-album-row \.list-name[\s\S]{0,220}white-space:normal/);
});

test('nested albums do not lose the phone width to desktop indentation', () => {
  assert.match(dashboardHtml, /#admOverlay \.plb-nest \{ padding-left:6px; margin:4px 0 8px 6px; \}/);
  assert.match(dashboardHtml, /#admOverlay \.plb-add \{ min-height:34px;/);
});
