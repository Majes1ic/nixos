{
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
