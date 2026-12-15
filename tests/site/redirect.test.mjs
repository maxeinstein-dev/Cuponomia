import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, existsSync } from 'node:fs';

// site/ is the build output of the Cloudflare Pages project behind cuponomia.maxsueleinstein.dev.
// The landing now lives at maxsueleinstein.dev/cuponomia/, so every path of the subdomain moves there.
const site = new URL('../../site/', import.meta.url);
const redirectsFile = new URL('_redirects', site);

const rules = () =>
  readFileSync(redirectsFile, 'utf8')
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line && !line.startsWith('#'))
    .map((line) => line.split(/\s+/));

test('every path of the subdomain moves permanently to the portfolio page', () => {
  assert.ok(existsSync(redirectsFile), 'site/_redirects is missing');
  assert.deepEqual(rules(), [['/*', 'https://maxsueleinstein.dev/cuponomia/', '301']]);
});

test('the subdomain serves no page of its own that could compete with the redirect', () => {
  assert.deepEqual(readdirSync(site), ['_redirects']);
});
