{ pkgs, lib, ... }:
let
  # Declarative file association mappings: bundleId -> [extensions]
  associations = {
    "com.adobe.Acrobat.Pro" = [ "pdf" ];
    "io.mpv" = [
      "mp4"
      "mkv"
      "mov"
      "webm"
      "m4v"
      "avi"
      "flv"
      "wmv"
    ];
    # VS Code is the default editor for source/text files. (Was Cursor,
    # com.todesktop.230313mzl4w4u92, which is no longer installed: every
    # rebuild then raised one macOS "keep using Code?" dialog per extension.)
    "com.microsoft.VSCode" = [
      "json"
      # Do NOT put "html" here: `duti -s ... html all` sets the editor as
      # handler for the `public.html` UTI in ALL roles, which macOS then
      # promotes to the http/https URL scheme handler — the editor ends up
      # being the default browser and OAuth flows (e.g. Notion Calendar's
      # "Sign in with Google") try to open in it. `urlSchemes` below explicitly
      # re-pins http/https to Chrome to defend against similar future breakage.
      "css"
      "py"
      "nix"
      "csv"
      "md"
      "js"
      "ts"
      "tsx"
      "jsx"
      "xml"
      "yaml"
      "yml"
      "toml"
      "sh"
      "log"
      "txt"
      "sql"
      "ipynb"
    ];
    "pl.maketheweb.cleanshotx" = [
      "jpg"
      "jpeg"
      "png"
      "heic"
      "gif"
      "webp"
      "tiff"
      "bmp"
      "svg"
    ];
    "org.m0k.transmission" = [ "torrent" ];
    "com.microsoft.Word" = [ "docx" "doc" ];
    "com.microsoft.Excel" = [ "xlsx" "xls" ];
    "com.microsoft.Powerpoint" = [ "pptx" "ppt" ];
    # Notion Calendar's bundle ID is still `com.cron.electron` (from its Cron origins).
    "com.cron.electron" = [ "ics" ];
    "com.lutzroeder.netron" = [
      "onnx"
      "pb"
      "tflite"
      "h5"
      "pt"
    ];
    # `.command` is a macOS-specific "run in Terminal" shell script.
    "com.mitchellh.ghostty" = [ "command" ];
    "com.eteks.sweethome3d.SweetHome3D" = [ "sh3d" "sh3f" ];
  };

  # URL scheme handlers: bundleId -> [schemes]. `duti -s <bundle> <scheme>`
  # sets the default app for a URL scheme (2-arg form, no role). Pinning
  # http/https keeps the default browser stable — otherwise a stray `all`-role
  # association (see the "html" warning above) can silently hijack it.
  urlSchemes = {
    "com.google.Chrome" = [
      "http"
      "https"
    ];
  };

  # Shell helpers for the activation script. macOS asks the user to confirm
  # every change of default app, so we only call duti when something would
  # actually change:
  #   - skip a bundle whose app LaunchServices can't find (not installed)
  #   - skip an extension / scheme whose current handler is already right
  # A failed check (empty output) never skips: we fall through to duti.
  dutiHelpers = ''
    _duti=${pkgs.duti}/bin/duti
    _lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
    _jxa() { /usr/bin/osascript -l JavaScript -e "ObjC.import('AppKit'); $1" 2>/dev/null; }
    _appMissing() {
      [ "$(_jxa "\$.NSWorkspace.sharedWorkspace.URLForApplicationWithBundleIdentifier('$1').isNil() ? 'no' : 'yes'")" = no ]
    }
    _extHandler() { "$_duti" -x "$1" 2>/dev/null | tail -n 1; }
    _schemeHandler() {
      _jxa "var u = \$.NSWorkspace.sharedWorkspace.URLForApplicationToOpenURL(\$.NSURL.URLWithString('$1://example.com')); u.isNil() ? ''' : \$.NSBundle.bundleWithURL(u).bundleIdentifier.js"
    }
    _setExt() {
      [ "$(_lower "$(_extHandler "$2")")" = "$(_lower "$1")" ] && return 0
      if ! "$_duti" -s "$1" "$2" all >/dev/null 2>&1; then
        echo "warning: duti could not associate .$2 with $1 (no LaunchServices UTI registered for this extension; skipping)"
      fi
    }
    _setScheme() {
      [ "$(_lower "$(_schemeHandler "$2")")" = "$(_lower "$1")" ] && return 0
      if ! "$_duti" -s "$1" "$2" >/dev/null 2>&1; then
        echo "warning: duti could not set $1 as $2:// handler (skipping)"
      fi
    }
  '';

  # One guarded block per app: skip it entirely if the app isn't installed.
  mkGuarded =
    setFn: what: mapping:
    lib.concatStringsSep "\n" (
      lib.mapAttrsToList (bundleId: items: ''
        if _appMissing ${bundleId}; then
          echo "warning: ${bundleId} is not installed; skipping its ${what}"
        else
          ${lib.concatMapStringsSep "\n  " (x: "${setFn} ${bundleId} ${x}") items}
        fi
      '') mapping
    );

in
{
  home.packages = [ pkgs.duti ];

  home.activation."configureDutiAppDefaults" = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ${dutiHelpers}
    ${mkGuarded "_setExt" "file associations" associations}
    ${mkGuarded "_setScheme" "URL schemes" urlSchemes}
  '';
}
