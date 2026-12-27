{ pkgs, ... }:

{
  packages = [
    pkgs.elmPackages.elm-format
    pkgs.watchexec
    pkgs.miniserve
    # glue: the TypeScript for the DuckDB store
    pkgs.cargo
    pkgs.rustc
    pkgs.nodejs
    pkgs.typescript
    pkgs.esbuild
    # the handbook
    pkgs.typst
    # the whole-app tests
    pkgs.playwright-test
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
    ./check-keys.sh && ./check-map.sh && elm-test "$@"
  '';

  # Everything, before a commit.
  scripts.check.exec = ''
    set -e
    cd "$DEVENV_ROOT"
    elm-format --validate src tests > /dev/null || { echo "Not formatted: run format"; exit 1; }
    ./check-keys.sh
    ./check-map.sh
    elm-test
    (cd jmap-stub && cargo test --quiet)
    glue-build
    e2e
  '';

  # Whole-app smoke tests (e2e/). Playwright and its browsers both come from nixpkgs.
  scripts.e2e.exec = ''
    set -e
    build
    [ -f glue/dist/store.bundle.js ] || glue-build
    garden-build
    (cd "$DEVENV_ROOT/jmap-stub" && cargo build --release --quiet --bin jmap-stub)
    cd "$DEVENV_ROOT/e2e"
    # The tests' gardens and copies of the app go in one folder, removed when the run ends.
    TMPDIR=$(mktemp -d /tmp/mental-log-e2e.XXXXXX)
    export TMPDIR
    trap 'rm -rf "$TMPDIR"' EXIT
    # Everything runs in lanes, side by side; a filter runs on its own.
    if [ $# = 0 ]; then ./lanes.sh; else playwright test "$@"; fi
  '';

  # Rebuild the store script: glue/src -> glue/dist.
  scripts.glue-build.exec = ''
    set -e
    npm --prefix glue ci --no-audit --no-fund
    tsc -p glue
    # DuckDB-WASM pulls in apache-arrow and friends by bare name; bundle them into one module the page can import.
    esbuild glue/dist/store.js --bundle --format=esm --outfile=glue/dist/store.bundle.js
  '';

  scripts.format.exec = ''
    elm-format --yes src tests vendor/ophelias-flowers/src 2>/dev/null || elm-format --yes src
  '';

  enterShell = ''
    echo "elm $(elm --version)  (run: devenv up | build | test | check | format)"
  '';
}
