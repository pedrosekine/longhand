import QtQuick
import QtQuick.Dialogs

// Finder's or Explorer's own folder picker, for the setup sheet's "Another
// folder" (2026-11-29). Loaded only by the Qt host on a Mac and on Windows,
// where Qt Quick's dialog is the system's; on Omarchy the path is typed,
// with Tab to complete it, and this module is never loaded.
FolderDialog {
  title: "Where are your notes?"
}
