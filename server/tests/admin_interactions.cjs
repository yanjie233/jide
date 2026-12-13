'use strict';
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const input = JSON.parse(fs.readFileSync(0, 'utf8'));
const elements = {};
for (const [id, attrs] of Object.entries(input.elements)) {
  elements[id] = {
    value: attrs.value || '', checked: false, hidden: 'hidden' in attrs,
    disabled: false, textContent: '', listeners: {},
    addEventListener(type, handler) { this.listeners[type] = handler; },
    replaceChildren() {}, append() {},
  };
}
let saved = {
  enabled: true, base_url: 'https://provider.example/v1', model: 'slow-model',
  timeout_seconds: 95, system_prompt: '已保存的中文提示词',
  default_system_prompt: '默认中文任务解析提示词', has_key: true,
};
const writes = [];
let tested = 0;
const context = {
  document: { getElementById(id) { assert.ok(elements[id], `missing element ${id}`); return elements[id]; },
    createElement() { return {append(){}, addEventListener(){}}; } },
  fetch: async (path, options) => {
    let data;
    if (path === '/api/admin/session') data = {csrf: 'isolated-csrf'};
    else if (path === '/api/admin/overview') data = {counts: {}, devices: [], logs: []};
    else if (path === '/api/admin/ai' && options.method === 'GET') data = {...saved};
    else if (path === '/api/admin/ai' && options.method === 'PUT') {
      assert.equal(options.headers['X-CSRF-Token'], 'isolated-csrf');
      const body = JSON.parse(options.body);
      writes.push(body);
      saved = {...saved, ...body};
      data = {ok: true};
    } else if (path === '/api/admin/ai/test') { tested++; data = {title: '测试任务', priority: 3, due: null}; }
    else throw Error(`unexpected fetch ${path}`);
    return {ok: true, status: 200, json: async () => data};
  },
  setTimeout() {return 1;}, clearTimeout() {}, console,
};
(async () => {
  vm.runInNewContext(input.script, context, {filename: 'admin.js'});
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(elements['system-prompt'].value, '已保存的中文提示词');
  assert.equal(elements['timeout'].value, 95);
  elements['system-prompt'].value = '正在编辑，尚未保存';
  await elements['reset-prompt'].listeners.click();
  assert.equal(elements['system-prompt'].value, saved.default_system_prompt);
  assert.equal(writes.length, 0, 'reset should update the draft only');
  const button = {disabled: false};
  await elements['ai-form'].listeners.submit({preventDefault(){}, submitter: button});
  assert.equal(writes.length, 1);
  assert.equal(writes[0].system_prompt, saved.default_system_prompt);
  assert.equal(writes[0].timeout_seconds, 95);
  assert.equal(writes[0].api_key, '');
  assert.equal(button.disabled, false);
  elements['system-prompt'].value = '保留数量、地点与补充说明。';
  await elements['ai-form'].listeners.submit({preventDefault(){}, submitter: button});
  assert.equal(writes[1].system_prompt, '保留数量、地点与补充说明。');
  assert.equal(elements['system-prompt'].value, writes[1].system_prompt);
  assert.equal(elements['api-key'].value, '');
  await elements['test-ai'].listeners.click();
  assert.equal(tested, 1);
  assert.ok(elements['ai-result'].textContent.includes('测试任务'));
  assert.equal(elements['test-ai'].disabled, false);
  console.log('prompt interactions passed');
})().catch(error => {console.error(error); process.exitCode = 1;});
