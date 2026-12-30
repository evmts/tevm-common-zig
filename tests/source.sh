# Source from the repository root. Temporary imports must live under tests.
reference=$(mktemp -d tests/.ref.XXXXXXXX)
trap 'rm -rf -- "$reference"' EXIT
upstream=https://raw.githubusercontent.com/evmts/tevm/371087904845352fe578cee068d1a767676a5522
for file in chains.js index.ts postQuantum.js; do
  curl -fsSL --retry 2 --max-time 60 "$upstream/packages/common/src/$file" -o "$reference/$file"
done
curl -fsSL --retry 2 --max-time 60 "$upstream/cli/src/utils/server.ts" -o "$reference/server.ts"
(cd "$reference" && sha256sum -c <<'SUMS'
0076c1b12d03e7325b82ab9d274dcdfb8a1deca7e46260c07ed08f95ad4f67c9  chains.js
5ba37ee09399e158bddf96e39015c3ff427277890169e784d3fe7c928c3645d7  index.ts
5d710e972c1d942c455552918c0f560c9baeab8917e7cca192a472b53c9bffe4  postQuantum.js
b97d8000303b3315faae769956c5221cd16d93e7f5b69417f521f60957fd2ee7  server.ts
SUMS
)
