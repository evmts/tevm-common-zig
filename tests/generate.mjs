// Regenerate the projection, keeping matching text in evmts/chains.
import { profiles, canonical, exportsFor, identity } from './references.mjs'
import { execFileSync } from 'node:child_process'
import { writeFileSync } from 'node:fs'
import assert from 'node:assert/strict'

const names = Object.keys(profiles).map(p => [p, exportsFor(p)])
const records = []
const indexes = new Map()
function index(chain) {
  const value = identity(chain)
  const key = JSON.stringify(value)
  if (!indexes.has(key)) indexes.set(key, records.push(value) - 1)
  return indexes.get(key)
}
canonical.forEach(index)
const aliases = names.map(([p, pairs]) => [p, pairs.map(([key, value]) => [key, index(value)])])
const lines = execFileSync('./zig-out/bin/registry', {
  input: JSON.stringify(records.map(r => r.id)), encoding: 'utf8'
}).trimEnd().split('\n')
assert.equal(lines.length, records.length)
const text = s => {
  assert.equal(typeof s, 'string')
  assert(!/[\u0000-\u001f]/.test(s))
  return JSON.stringify(s)
}
const out = ['.{', '    .records = .{']
records.forEach(({ id, name, symbol }, i) => {
  const fields = ['.id = ' + id]
  const original = JSON.parse(lines[i])
  if (name !== original?.name) fields.push('.name = ' + text(name))
  if (symbol !== original?.symbol) fields.push('.symbol = ' + text(symbol))
  out.push('        .{ ' + fields.join(', ') + ' },')
})
out.push('    },', '    .canonical_count = ' + canonical.length + ',')
for (const [profile, list] of aliases) {
  out.push('    .' + profile + ' = .{')
  for (const [name, i] of list) out.push('        .{ .key = ' + text(name) + ', .index = ' + i + ' },')
  out.push('    },')
}
out.push('}', '')
writeFileSync(process.argv[3], out.join('\n'))
console.log('Generated', records.length, 'identities,', canonical.length, 'canonical')
