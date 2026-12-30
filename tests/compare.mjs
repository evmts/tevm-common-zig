import assert from 'node:assert/strict'
import { readFileSync, writeFileSync } from 'node:fs'
import { pathToFileURL } from 'node:url'
import { execFileSync } from 'node:child_process'
import { canonical, profiles, exportsFor, getCommonByChainId, identity } from './references.mjs'

// Load just the two checksum-pinned declarations. Do not start a Tevm server.
const source = readFileSync(process.argv[3], 'utf8')
assert(source.includes("import { type Common, getCommonByChainId, tevmDefault } from '@tevm/common'"))
const pattern = source.match(/^const DECIMAL_UINT_RE = .*$/m)?.[0]
const resolve = source.match(/^export const resolveServerChain = [\s\S]+?^\}/m)?.[0]
assert(pattern && resolve, 'Review the pinned server source before changing the extraction')
const module = new URL('resolve.mts', pathToFileURL(process.argv[3]))
writeFileSync(module, [
  "import { getCommonByChainId, tevmDefault } from './index.ts'",
  pattern, resolve
].join('\n'))
const { resolveServerChain } = await import(module)
const cases = [], expected = []
function add(input, result) {
  cases.push(input)
  expected.push(identity(result))
}
for (const [profile, definitions] of Object.entries(profiles)) {
  for (const [key, network] of exportsFor(profile)) add({ named: { profile, key } }, network)
  for (const key of ['', 'MAINNET', 'toString', '__proto__', 'doesNotExist']) {
    assert.equal(Object.hasOwn(definitions, key), false)
    add({ named: { profile, key } }, null)
  }
}
for (const { id } of canonical) add({ numeric: id }, getCommonByChainId(id))
for (const id of [0, 42_424_242, Number.MAX_SAFE_INTEGER, 2 ** 53]) {
  add({ numeric: id }, getCommonByChainId(id))
}
const spellings = ['', '0', '00', '01', '+1', '-1', '-0', '0x1', '2e0', '1.0', '1_0', '0 1',
  '00000', '１', '١', '1\u0085', '\u200b1', '1\0', '9007199254740991', '9007199254740992',
  '9'.repeat(2048), ' ', '\r\n0', '900', '999', '31337']
for (const code of [9, 10, 11, 12, 13, 32, 160, 0x1680,
  ...Array.from({length: 11}, (_, i) => 0x2000 + i),
  0x2028, 0x2029, 0x202f, 0x205f, 0x3000, 0xfeff]) {
  const ch = String.fromCodePoint(code)
  spellings.push(ch + '1' + ch, '1' + ch + '2')
}
const otherIds = new Set()
for (const { id } of canonical) {
  spellings.push(String(id))
  otherIds.add(id - 1).add(id + 1)
}
for (const p of ['legacy', 'patched']) {
  for (const [, network] of exportsFor(p)) otherIds.add(network.id)
}
for (const id of otherIds) {
  add({ numeric: id }, getCommonByChainId(id))
  spellings.push(String(id))
}
let seed = 7009
for (let i = 0; i < 1024; i++) {
  seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0
  spellings.push(String(seed))
  const wide = 33 + (i % 21)
  const id = 2 ** (wide - 1) + seed
  add({ numeric: id }, getCommonByChainId(id))
  spellings.push(String(id))
}
let invalid = 0
for (const server of spellings) {
  let value
  try { value = resolveServerChain(server) }
  catch (e) {
    assert.equal(e.message, 'Chain ID must be an unsigned safe integer')
    invalid++
  }
  add({ server }, value)
}
const results = execFileSync('./zig-out/bin/network-fixture', {
  input: JSON.stringify(cases), encoding: 'utf8', maxBuffer: 4 << 20
}).trimEnd().split('\n').map(s => JSON.parse(s))
assert.equal(results.length, expected.length)
for (let i = 0; i < cases.length; i++) assert.deepEqual(results[i], expected[i], JSON.stringify(cases[i]))
console.log('Matched', cases.length, 'records, including', invalid, 'invalid server inputs')
