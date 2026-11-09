import assert from 'node:assert/strict'
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import test from 'node:test'
import { installBinary } from './create-sqln/install-binary.mjs'

test('an installer failure preserves the prior executable and a retry publishes the replacement', () => {
  const directory = mkdtempSync(join(tmpdir(), 'sqln-install-'))
  try {
    const target = join(directory, 'sqln')
    const source = join(directory, 'new-sqln')
    writeFileSync(target, 'old')
    assert.throws(() => installBinary(join(directory, 'missing'), target))
    assert.equal(readFileSync(target, 'utf8'), 'old')
    writeFileSync(source, 'new')
    installBinary(source, target)
    assert.equal(readFileSync(target, 'utf8'), 'new')
  } finally {
    rmSync(directory, { recursive: true, force: true })
  }
})
