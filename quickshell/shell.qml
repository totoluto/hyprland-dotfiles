import Quickshell
import qs.modules.hub
import qs.modules.osd
import qs.services

ShellRoot {
    ShellHub { id: island }
    Variants {
        model: Displays.islands
        VolumeOsd {
            required property var modelData
            mainScreen: modelData
            suppressed: island.expanded
        }
    }
}
