{ pkgs, ... }:

{
  packages = [
    pkgs.elmPackages.elm-format
    pkgs.watchexec
    pkgs.miniserve
    # glue: orgize compiled to WASM, plus the TypeScript that wraps it
    pkgs.cargo
    pkgs.rustc
    pkgs.lld
    pkgs.wasm-bindgen-cli
    pkgs.nodejs
    pkgs.typescript
    pkgs.esbuild
    # the handbook
    pkgs.typst
  ];

  languages.elm = {
    enable = true;
  };

  # `devenv up` starts three processes:
  #   elm: rebuilds dist/elm.js whenever the app or the flowers sources change
  #   web: serves the project on http://127.0.0.1:8000
  #   jmap-stub: the DuckDB-backed JMAP task server on http://127.0.0.1:8090
  # The page reloads itself when dist/elm.js is rebuilt.
  processes = {
    elm.exec = ''
      mkdir -p dist
      exec watchexec --debounce 200ms \
        -w src -w tests -w vendor/ophelias-flowers/src -w elm.json \
        -- elm make src/Main.elm --output=dist/elm.js
    '';

    web.exec = "exec miniserve --interfaces 127.0.0.1 --port 8000 .";

    # The JMAP stub (jmap-stub/): keeps tasks in DuckDB for the :jmap sync, on port 8090.
    jmap-stub.exec = ''
      cd jmap-stub
      exec cargo run --quiet
    '';
  };

  scripts.build.exec = ''
    mkdir -p dist
    elm make src/Main.elm --output=dist/elm.js
  '';

  scripts.garden-build.exec = ''
    cd jmap-stub && cargo build --release --bin garden
  '';

  # docs/handbook.typ -> docs/handbook.pdf, in the app's own fonts.
  scripts.handbook.exec = ''
    set -e
    # Typst cannot read woff2, so unpack the app's Latin fonts for it.
    fonts=$(mktemp -d)
    trap 'rm -rf "$fonts"' EXIT
    cp fonts/*-latin.woff2 "$fonts"/
    for file in "$fonts"/*.woff2; do ${pkgs.woff2}/bin/woff2_decompress "$file"; done
    typst compile --ignore-system-fonts \
      --font-path "$fonts" --font-path ${pkgs.dejavu_fonts}/share/fonts \
      docs/handbook.typ docs/handbook.pdf "$@"
  '';

  scripts.release.exec = ''
    ./release.sh
  '';

  scripts.test.exec = ''
    ./check-keys.sh && elm-test "$@"
  '';

  # Rebuild the orgize WASM module and the TypeScript glue around it.
  # glue/rust  -> cargo builds org_wasm.wasm
  # glue/wasm  <- wasm-bindgen writes the JS and typings
  # glue/dist  <- tsc compiles glue/src
  scripts.glue-build.exec = ''
    set -e
    npm --prefix glue ci --no-audit --no-fund
    cargo build --manifest-path glue/rust/Cargo.toml --release --target wasm32-unknown-unknown
    wasm-bindgen --target web --out-dir glue/wasm \
      glue/rust/target/wasm32-unknown-unknown/release/org_wasm.wasm
    tsc -p glue
    # DuckDB-WASM pulls in apache-arrow and friends by bare name; bundle them into one module the page can import.
    esbuild glue/dist/store.js --bundle --format=esm --outfile=glue/dist/store.bundle.js
  '';

  scripts.format.exec = ''
    elm-format --yes src tests vendor/ophelias-flowers/src 2>/dev/null || elm-format --yes src
  '';

  enterShell = ''
    echo "elm $(elm --version)  (run: devenv up | build | test | format)"
  '';
}
