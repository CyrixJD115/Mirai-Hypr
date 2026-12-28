pragma ComponentBehavior: Bound
pragma Singleton
import qs.modules.common
import qs.modules.common.functions
import qs.services
import Quickshell

Singleton {
    id: root

    enum Action {
        Copy,
        Edit,
        Search,
        CharRecognition,
        Record,
        RecordWithSound
    }

    // Local images go straight to the chosen provider. A URL-only engine
    // cannot accept them without first publishing the image somewhere.
    property string provider: {
        const base = Config.options.search.imageSearch.imageSearchEngineBaseUrl
        if (/^https:\/\/lens\.google\.com\//i.test(base)) return "lens"
        if (/^https:\/\/(www\.)?saucenao\.com\//i.test(base)) return "saucenao"
        return "unsupported"
    }
    readonly property string providerName: provider === "lens" ? "Google Lens"
        : provider === "saucenao" ? "SauceNAO" : Translation.tr("Choose a provider")
    readonly property string lensSearchScriptPath: FileUtils.trimFileProtocol(`${Directories.scriptPath}/images/lens-search.sh`)

    signal regionRequested(string mode)

    function searchRegion(mode = "") {
        root.regionRequested(mode)
    }

    function recognizeText() {
        root.regionRequested("ocr")
    }

    function searchClipboard() {
        Quickshell.execDetached(["bash", root.lensSearchScriptPath, "--provider", root.provider, "--clipboard"])
    }

    function searchFile() {
        Quickshell.execDetached(["bash", root.lensSearchScriptPath, "--provider", root.provider, "--file"])
    }

    function getCommand(x, y, width, height, screenshotPath, action, saveDir = "") {
        const rx = Math.round(x);
        const ry = Math.round(y);
        const rw = Math.round(width);
        const rh = Math.round(height);
        const geometry = `${rw}x${rh}+${rx}+${ry}`
        const slurpRegion = `${rx},${ry} ${rw}x${rh}`
        // Keep only an open descriptor for the full screen. Unlink it before
        // running any tools so cancellation or failure leaves no frame behind.
        const withFrame = (command, ...args) => [
            "bash", "-c", 'set -eo pipefail; exec < "$1"; rm -f -- "$1"; ' + command,
            "region", screenshotPath, geometry, ...args
        ]
        const crop = 'magick png:- -crop "$2" +repage png:-'
        switch (action) {
            case ScreenshotAction.Action.Copy:
                if (!saveDir) return withFrame(crop + " | wl-copy")
                return withFrame(`mkdir -p -- "$3"
                    ${crop} | tee >(wl-copy) > "$3/screenshot-$(date '+%Y-%m-%d_%H.%M.%S').png"`, saveDir)
            case ScreenshotAction.Action.Edit:
                return withFrame(crop + ' | "$3" -f -', Config.options.regionSelector.annotation.useSatty ? "satty" : "swappy")
            case ScreenshotAction.Action.Search:
                return withFrame('exec bash "$3" --provider "$4" --region "$2"', root.lensSearchScriptPath, root.provider)
            case ScreenshotAction.Action.CharRecognition:
                return withFrame(`
                    languages=$(tesseract --list-langs | awk 'NR>1 && $1 != "osd" && $1 != "equ" {print $1}' | paste -sd+) || {
                        notify-send 'Text recognition' 'Install Tesseract and a language pack.'
                        exit 1
                    }
                    text=$(${crop} | tesseract stdin stdout -l "$languages") && [[ -n $text ]] || {
                        notify-send 'Text recognition' 'No text found in the selected area.'
                        exit 1
                    }
                    printf '%s' "$text" | wl-copy
                `)
            case ScreenshotAction.Action.Record:
                return ["bash", "-c", `${Directories.recordScriptPath} --region '${slurpRegion}'`]
                break;
            case ScreenshotAction.Action.RecordWithSound:
                return ["bash", "-c", `${Directories.recordScriptPath} --region '${slurpRegion}' --sound`]
                break;
            default:
                console.warn("[Region Selector] Unknown snip action, skipping snip.");
                return;
        }
    }
}
