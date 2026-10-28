import { test } from 'node:test';
import assert from 'node:assert/strict';
import { verifyUpstream } from '../verify-upstream.mjs';

test('현재 체크아웃은 upstream 기준선과 일치한다', () => {
  assert.deepEqual(verifyUpstream(), []);
});
