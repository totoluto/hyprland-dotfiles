import Quickshell
import qs.modules.hub
import qs.modules.osd

ShellRoot {
    ShellHub { id: island }
    VolumeOsd { mainScreen: island.expanded ? null : island.mainScreen }
}
