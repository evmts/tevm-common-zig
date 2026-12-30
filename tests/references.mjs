import assert from 'node:assert/strict'
import * as viem from 'viem/chains'
import { pathToFileURL } from 'node:url'
import legacy from './legacy/profile.mjs'
import patched from './patched/profile.mjs'

const workspace = await import(pathToFileURL(process.argv[2]))
const { chainsById, getCommonByChainId } = workspace
for (const [key, value] of Object.entries(viem)) assert.equal(workspace[key], value, key)
assert.equal(workspace.tevmDefault, viem.foundry)
export const profiles = { workspace, legacy, patched }
export const identity = c => c ? { id: c.id, name: c.name, symbol: c.nativeCurrency.symbol } : null
export const exportsFor = profile => Object.entries(profiles[profile])
  .filter(([, chain]) => Number.isSafeInteger(chain?.id))
  .sort(([a], [b]) => a < b ? -1 : a > b ? 1 : 0)
export const canonical = Object.values(chainsById)
  .filter(c => getCommonByChainId(c.id) === c)
  .sort((a, b) => a.id - b.id)
export { getCommonByChainId }
assert.equal(canonical.length, 729)
assert.deepEqual(Object.keys(profiles).map(key => exportsFor(key).length), [758, 334, 330])
