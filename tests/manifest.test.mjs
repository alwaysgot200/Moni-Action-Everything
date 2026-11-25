// 清单 / 语言包一致性检查：node --test tests/*.test.mjs
import { readFileSync, existsSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import test from 'node:test';
import assert from 'node:assert/strict';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const manifest = JSON.parse(readFileSync(join(root, 'action.json'), 'utf8'));
const locales = Object.fromEntries(
  ['zh-CN', 'en'].map((lang) => [
    lang,
    JSON.parse(readFileSync(join(root, 'locales', `${lang}.json`), 'utf8')),
  ]),
);

function referencedKeys() {
  const keys = new Set();
  if (manifest.display?.key) keys.add(manifest.display.key);
  if (manifest.setup?.label?.key) keys.add(manifest.setup.label.key);
  for (const page of manifest.settings?.pages ?? []) {
    if (page.label_key) keys.add(page.label_key);
  }
  for (const spec of Object.values(manifest.options ?? {})) {
    if (spec.label_key) keys.add(spec.label_key);
    if (spec.help_key) keys.add(spec.help_key);
  }
  for (const file of ['main.lua', 'setup.lua']) {
    const source = readFileSync(join(root, file), 'utf8');
    for (const match of source.matchAll(/ctx\.t\(\s*["']([^"']+)["']/g)) {
      keys.add(match[1]);
    }
  }
  return [...keys].sort();
}

function scanLiteralKeys() {
  const text = `${readFileSync(join(root, 'main.lua'), 'utf8')}\n${readFileSync(
    join(root, 'setup.lua'),
    'utf8',
  )}`;
  const keys = new Set();
  for (const match of text.matchAll(/fail\(\s*"[^"]+",\s*"([^"]+)"/g)) keys.add(match[1]);
  for (const match of text.matchAll(/ctx\.t\(\s*["']([^"']+)["']/g)) keys.add(match[1]);
  for (const match of text.matchAll(/t\(\s*state == "reused"\s*\?\s*"([^"]+)"\s*:\s*"([^"]+)"/g)) {
    keys.add(match[1]);
    keys.add(match[2]);
  }
  return [...keys].sort();
}

test('manifest 是 v2、ID/版本合法且面向 Windows x64', () => {
  assert.equal(manifest.schema, 'moni-action-v2');
  assert.match(manifest.id, /^[0-9a-f]{32}$/);
  assert.match(manifest.version, /^\d+\.\d+\.\d+$/);
  assert.equal(manifest.type, 'script');
  assert.equal(manifest.entry, 'main.lua');
  assert.deepEqual(manifest.compat.platforms, ['windows']);
  assert.deepEqual(manifest.applies_to, []);
});

test('随包程序声明存在且文件已入库', () => {
  assert.equal(manifest.programs.length, 1);
  const program = manifest.programs[0];
  assert.equal(program.id, 'everything');
  assert.match(program.bundled, /^bin\/.+\.exe$/);
  assert.ok(existsSync(join(root, program.bundled)), `${program.bundled} 缺失`);
  assert.ok(existsSync(join(root, 'bin', 'Everything.lng')), '语言包缺失');
  assert.ok(manifest.permissions.includes(`process.spawn:${program.id}`));
});

test('清单与脚本引用的文案在两种语言里都存在', () => {
  const keys = [...new Set([...referencedKeys(), ...scanLiteralKeys()])];
  for (const lang of ['zh-CN', 'en']) {
    const missing = keys.filter((key) => !(key in locales[lang]));
    assert.deepEqual(missing, [], `${lang} 缺少文案：${missing.join(', ')}`);
  }
});

test('两种语言的键集合一致（允许翻译省略时由回退兜底，但这里要求严格对齐）', () => {
  const zh = Object.keys(locales['zh-CN']).sort();
  const en = Object.keys(locales.en).sort();
  assert.deepEqual(zh, en);
});

test('选项默认值落在声明范围内', () => {
  for (const [name, spec] of Object.entries(manifest.options ?? {})) {
    if (spec.type === 'integer' || spec.type === 'number') {
      assert.ok(spec.default >= spec.min && spec.default <= spec.max, `${name} 默认值越界`);
    }
    if (spec.type === 'enum') {
      assert.ok(spec.values.includes(spec.default), `${name} 默认值不在枚举内`);
    }
  }
});
