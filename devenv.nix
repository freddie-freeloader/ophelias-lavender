{ pkgs, ... }:

{
  packages = [
    pkgs.elmPackages.elm-format
    pkgs.watchexec
    pkgs.python3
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
        -w src -w vendor/ophelias-flowers/src -w elm.json \
        -- elm make src/Main.elm --output=dist/elm.js
    '';

    web.exec = "exec python3 -m http.server 8000 --bind 127.0.0.1";
  };

  scripts.build.exec = ''
    mkdir -p dist
    elm make src/Main.elm --output=dist/elm.js
  '';

  scripts.format.exec = ''
    elm-format --yes src vendor/ophelias-flowers/src 2>/dev/null || elm-format --yes src
  '';

  enterShell = ''
    echo "elm $(elm --version)  (run: devenv up | build | format)"
  '';
}
