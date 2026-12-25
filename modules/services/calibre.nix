{ lib, ... }:
{
  # calibre-web 0.6.27 has security issues and does not support SQLAlchemy 2.1,
  # which nixpkgs now has. Remove this overlay and the calibre-web folder once
  # nixpkgs has 0.6.28: https://github.com/NixOS/nixpkgs/pull/605945
  nixpkgs.overlays = [
    (final: prev: {
      calibre-web = prev.calibre-web.overridePythonAttrs (old: {
        # nixpkgs checks that this matches the Python project name
        pname = "calibreweb";
        version = "0.6.28";
        src = final.fetchFromGitHub {
          owner = "janeczku";
          repo = "calibre-web";
          tag = "0.6.28";
          hash = "sha256-OMn2DejOvx2Mf4j+U33DG5YdkL0irUpEcJ8VTTEk+dY=";
        };
        patches = [
          ./calibre-web/default-logger.patch
          ./calibre-web/db-migrations.patch
        ];
        dependencies =
          lib.filter (p: lib.getName p != "netifaces-plus") old.dependencies
          ++ (with final.python3Packages; [
            beautifulsoup4
            flask-themes2
            psutil
          ]);
        pythonRelaxDeps = old.pythonRelaxDeps ++ [ "urllib3" ];
      });

      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (pyFinal: pyPrev: {
          flask-themes2 = pyFinal.buildPythonPackage {
            pname = "flask-themes2";
            version = "2.0.0";
            pyproject = true;
            src = final.fetchFromGitHub {
              owner = "sysr-q";
              repo = "flask-themes2";
              tag = "2.0.0";
              hash = "sha256-R0+ebog9sh6EnB/pWm3mfDV9EjuC1F4EYhjEbyI8BKI=";
            };
            build-system = [ pyFinal.flit-core ];
            dependencies = [ pyFinal.flask ];
            nativeCheckInputs = [ pyFinal.pytestCheckHook ];
            pythonImportsCheck = [ "flask_themes2" ];
          };

          # These don't build with the current nixpkgs. The flask ones do not
          # support flit_core 4 (flask-principal also has an invalid "author"
          # key), and comicapi wants an older importlib-metadata. Remove each one
          # once the package builds without it.
          flask-dance = pyPrev.flask-dance.overridePythonAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              substituteInPlace pyproject.toml \
                --replace-fail "flit_core >=3.2,<4" "flit_core >=3.2"
            '';
          });
          flask-principal = pyPrev.flask-principal.overridePythonAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              substituteInPlace pyproject.toml \
                --replace-fail "flit_core<4" "flit_core" \
                --replace-fail 'author = [{ name = "Ali Afshar" }]' ""
            '';
          });
          comicapi = pyPrev.comicapi.overridePythonAttrs (old: {
            pythonRelaxDeps = old.pythonRelaxDeps ++ [ "importlib-metadata" ];
          });
        })
      ];
    })
  ];

  # nixpkgs.overlays = [
  #   (final: prev: {
  #     calibre =
  #       let
  #         cudaLessOnnxruntime = final.onnxruntime.override { cudaSupport = false; };
  #       in
  #       prev.calibre.override {
  #         piper-tts = final.piper-tts.override {
  #           onnxruntime = cudaLessOnnxruntime;
  #           piper-phonemize = final.piper-phonemize.override {
  #             onnxruntime = cudaLessOnnxruntime;
  #           };
  #         };
  #       };
  #   })
  # ];

  services.calibre-web = {
    enable = true;
    listen.port = 9088;
    options = {
      enableBookUploading = true;
      enableBookConversion = true;
      #      calibreLibrary = "/data/media/calibre/books";
    };
  };

  users.users.calibre-web = {
    extraGroups = [
      "media"
    ];
  };

  # calibre-web's app.db (users, settings, shelves). The Calibre library itself
  # is wherever it was configured in the web UI; if that's under /data/media
  # it is intentionally not backed up.
  custom.backups.calibre-web = {
    paths = [ "/var/lib/calibre-web" ];
    stopServices = [ "calibre-web.service" ];
    restore.pathOwnership."/var/lib/calibre-web" = {
      user = "calibre-web";
      group = "calibre-web";
    };
  };

  custom.services.caddy.virtualHosts."books.494203.xyz" = {
    friends = true;
    extraConfig = ''
      reverse_proxy http://localhost:9088
    '';
  };
}
