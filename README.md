# Tevm network lookup in Zig

Find a network by export name, look up a canonical chain ID, or parse the
chain argument used by Tevm's local server. Each result contains a numeric
`id`, a display `name` and a native currency `symbol`. The library makes no
requests and needs no allocator.

A chain ID alone cannot identify every named export. In the old package,
`zoraTestnet` is Zora Goerli Testnet on ID 999. Tevm's current workspace
looks up ID 999 as HyperEVM. Choose a profile when reading names and keep
the original name if it matters to your application.

## Run the example

Use Zig 0.17.1 on Linux. The first build fetches a pinned copy of
[evmts/chains](https://github.com/evmts/chains/tree/001e71ebdf4d336ff1333d66da0e503fcef22f25).
No JavaScript tools are needed to build or run the library.

```sh
git clone https://github.com/evmts/tevm-common-zig.git
cd tevm-common-zig
zig build test --summary all
zig build example
```

The [example](examples/network.zig) writes one line to standard error.

```text
999: Zora Goerli Testnet / HyperEVM
```

## Use it in an application

From your application, select the reviewed commit of the checkout above.

```sh
revision=$(git -C ../tevm-common-zig rev-parse HEAD)
zig fetch --save=tevm_common "https://github.com/evmts/tevm-common-zig/archive/$revision.tar.gz"
```

In `build.zig`, add these lines after creating your executable. Use the
same target and optimization settings for both modules.

```zig
const common = b.dependency("tevm_common", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("tevm_common", common.module("tevm_common"));
```

Copy the [example](examples/network.zig) into your executable's source
file and run it. Expect the same line. Pin the package revision and hash
in your project's `build.zig.zon`. Keep the prior manifest to roll back.

## Pick the right lookup

| Function | Accepts | Missing or invalid input |
|---|---|---|
| `named(profile, key)` | A case-sensitive network export | Returns `null`. The name must exist in that profile. |
| `getCommonByChainId(id)` | A `u64` in the workspace's canonical set | Returns `null`, including for zero. |
| `parseServerId(text)` | The workspace server's unsigned decimal string | Returns `error.InvalidChainId`. |
| `resolveServerChain(text, &scratch)` | The same string | Rejects invalid text. An unregistered number gets `ZEVM <id>` and the workspace default symbol. |

The server accepts 0 through 9007199254740991. It trims ECMAScript
whitespace, including the byte order mark. It rejects signs, leading
zeroes on multi-digit numbers, exponents, separators and invalid UTF-8.

```zig
const common = @import("tevm_common");
var scratch: common.NameBuffer = undefined;
const local = try common.resolveServerChain(" 0 ", &scratch);
// local.name is "ZEVM 0" and borrows scratch.
```

Keep `scratch` alive and unchanged until you finish reading an unregistered
network's name. Use separate buffers for simultaneous results. Registered
names and symbols have static lifetime.

## Reference versions

| Profile | Source | Names | Default |
|---|---|---:|---|
| `.workspace` | [Tevm 2.0.0](https://github.com/evmts/tevm/blob/371087904845352fe578cee068d1a767676a5522/packages/common/src/chains.js) and viem 2.58.10 | 758 | Foundry, 31337 |
| `.legacy` | @tevm/common 1.0.0-next.148 and viem 2.46.0 | 334 | tevm-devnet, 900 |
| `.patched` | @tevm/common 1.0.0-rc.151 with the [Tevm Test patch](https://github.com/evmts/tevm-test/tree/bf2f937afbaf96ce761624ae400dd346ca9e272c/patches) and viem 2.58.14 | 330 | tevm-devnet, 900 |

The first 729 identities in [the generated table](src/catalog.zon) are
the canonical workspace IDs in ascending order. Remaining records preserve
other names and currency symbols for the same ID or a different release.
Each sorted export list points into that shared table. A missing name or
symbol in the table means the pinned registry supplies it. All lookups use
binary search.

This is a display projection. A matching number, label or currency symbol
cannot establish network identity. Keep RPC configuration, signing, fork
rules, custom chains and the full JavaScript chain objects with the caller.
No endpoint, account or hardfork is selected by this package.

## Check the reference data

Use Linux, Node 26.15.1, npm, curl, Bash, patch and sha256sum. The
comparison downloads pinned public packages and verifies the source
digests before loading the chain map and the server's input function.
It never starts a server. CI requires this comparison on every push and
pull request, including changes to the registry pin.

```sh
bash tests/install.sh
bash tests/compare.sh
```

The comparison regenerates the table in a temporary directory, checks
for an exact match and tests the Zig API against all named exports,
canonical IDs and generated server inputs. To update a pin, review the
JavaScript code and the licenses first. Update its digest and lockfile,
then inspect the generated changes before replacing the table.

```sh
zig build registry
(
  set -euo pipefail
  source tests/source.sh
  node tests/generate.mjs "$reference/index.ts" "$reference/catalog.zon"
  diff -u src/catalog.zon "$reference/catalog.zon"
)
```

A nonzero diff means the candidate changed. Check the profile counts,
alias choices and symbols before accepting it. Re-run both the native and
reference tests after any change. The catalog contains factual identifiers
and display fields. The upstream projects retain their own licenses.
