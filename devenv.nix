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
  ];

  languages.elm = {
    enable = true;
  };

  # `devenv up` starts both processes:
  #   elm: rebuilds dist/elm.js whenever the app or the flowers sources change
  #   web: serves the project on http://127.0.0.1:8000
  # The page reloads itself when dist/elm.js is rebuilt.
  processes = {
    elm.exec = ''
      mkdir -p dist
      exec watchexec --debounce 200ms \
        -w src -w tests -w vendor/ophelias-flowers/src -w elm.json \
        -- elm make src/Main.elm --output=dist/elm.js
    '';

    web.exec = "exec miniserve --interfaces 127.0.0.1 --port 8000 .";
  };

  scripts.build.exec = ''
    mkdir -p dist
    elm make src/Main.elm --output=dist/elm.js
  '';

  scripts.test.exec = ''
    elm-test "$@"
  '';

  # Rebuild the orgize WASM module and the TypeScript glue around it.
  # glue/rust  -> cargo builds org_wasm.wasm
  # glue/wasm  <- wasm-bindgen writes the JS and typings
  # glue/dist  <- tsc compiles glue/src
  scripts.glue-build.exec = ''
    set -e
    cargo build --manifest-path glue/rust/Cargo.toml --release --target wasm32-unknown-unknown
    wasm-bindgen --target web --out-dir glue/wasm \
      glue/rust/target/wasm32-unknown-unknown/release/org_wasm.wasm
    tsc -p glue
  '';

  scripts.format.exec = ''
    elm-format --yes src tests vendor/ophelias-flowers/src 2>/dev/null || elm-format --yes src
  '';

  enterShell = ''
    echo "elm $(elm --version)  (run: devenv up | build | test | format)"
  '';
}
