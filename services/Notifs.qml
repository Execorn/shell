pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Caelestia
import Caelestia.Config
import qs.components.misc
import qs.services
import qs.utils

Singleton {
    id: root

    property list<NotifData> list: []
    readonly property list<NotifData> notClosed: list.filter(n => !n.closed)
    readonly property list<NotifData> popups: list.filter(n => n.popup)
    property alias dnd: props.dnd

    property bool loaded

    function hasFullscreen(): bool {
        for (const monitor of Hypr.monitors.values) {
            if (monitor?.activeWorkspace?.toplevels?.values?.some(t => t?.lastIpcObject?.fullscreen > 1) ?? false)
                return true;
        }
        return false;
    }

    function shouldShowPopup(): bool {
        if (props.dnd || [...Visibilities.screens.values()].some(v => v.sidebar))
            return false;
        if (GlobalConfig.notifs.fullscreen === "off" && hasFullscreen())
            return false;
        return true;
    }

    onDndChanged: {
        if (!root.loaded || !GlobalConfig.utilities.toasts.dndChanged)
            return;

        if (dnd)
            Toaster.toast(qsTr("Do not disturb enabled"), qsTr("Popup notifications are now disabled"), "do_not_disturb_on");
        else
            Toaster.toast(qsTr("Do not disturb disabled"), qsTr("Popup notifications are now enabled"), "do_not_disturb_off");
    }

    onListChanged: {
        if (loaded)
            saveTimer.restart();
    }

    Timer {
        id: saveTimer

        interval: 1000
        onTriggered: storage.setText(JSON.stringify(root.notClosed.map(n => ({
                    time: n.time,
                    id: n.id,
                    summary: n.summary,
                    body: n.body,
                    appIcon: n.appIcon,
                    appName: n.appName,
                    image: n.image,
                    expireTimeout: n.expireTimeout,
                    urgency: n.urgency,
                    resident: n.resident,
                    hasActionIcons: n.hasActionIcons,
                    actions: n.actions
                }))))
    }

    PersistentProperties {
        id: props

        property bool dnd
        property string mutedAppsJson: "{}"

        reloadableId: "notifs"
    }

    readonly property string mutedAppsJson: props.mutedAppsJson

    function getMutedApps(): var {
        try {
            return JSON.parse(props.mutedAppsJson || "{}");
        } catch (e) {
            return {};
        }
    }

    function saveMutedApps(muted: var): void {
        props.mutedAppsJson = JSON.stringify(muted);
    }

    function isAppMuted(appName: string): bool {
        if (!appName)
            return false;
        const muted = getMutedApps();
        const exp = muted[appName];
        if (exp === undefined)
            return false;
        if (exp === 0)
            return true;
        if (Date.now() < exp) {
            return true;
        } else {
            delete muted[appName];
            saveMutedApps(muted);
            return false;
        }
    }

    function muteApp(appName: string, hours: real): void {
        if (!appName)
            return;
        const muted = getMutedApps();
        if (hours === 0) {
            muted[appName] = 0;
        } else {
            muted[appName] = Date.now() + Math.round(hours * 3600 * 1000);
        }
        saveMutedApps(muted);
    }

    function unmuteApp(appName: string): void {
        if (!appName)
            return;
        const muted = getMutedApps();
        delete muted[appName];
        saveMutedApps(muted);
    }

    NotificationServer {
        id: server

        keepOnReload: false
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: notif => {
            const now = Date.now();
            const duplicate = root.notClosed.find(existing =>
                existing.appName === notif.appName &&
                existing.summary === notif.summary &&
                existing.body === notif.body &&
                (existing.popup || (now - existing.time.getTime() < 2000))
            );
            if (duplicate) {
                duplicate.time = new Date();
                duplicate.updateTimeStr();
                if (root.shouldShowPopup() && !root.isAppMuted(notif.appName)) {
                    duplicate.popup = true;
                    duplicate.timer.restart();
                }
                return;
            }

            notif.tracked = true;

            const comp = notifComp.createObject(root, {
                popup: root.shouldShowPopup() && !root.isAppMuted(notif.appName),
                notification: notif
            });
            root.list = [comp, ...root.list];
        }
    }

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.state}/notifs.json`
        onLoaded: {
            const data = JSON.parse(text());
            for (const notif of data) {
                const properties = Object.assign({}, notif);

                // Backwards compatibility for old notifications
                if (properties.notificationId === undefined && properties.id !== undefined)
                    properties.notificationId = properties.id;

                delete properties.id;
                root.list.push(notifComp.createObject(root, properties));
            }
            root.list.sort((a, b) => b.time - a.time);
            root.loaded = true;
        }
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound) {
                root.loaded = true;
                Qt.callLater(() => setText("[]"));
            }
        }
    }

    function clearAll(): void {
        const toRemove = root.list.slice();
        if (toRemove.length === 0)
            return;

        root.list = [];
        if (root.loaded) {
            saveTimer.stop();
            storage.setText("[]");
        }

        for (const notif of toRemove)
            notif.disposeDetached();
    }

    function clearApp(appName: string): void {
        const kept = [];
        const removed = [];
        for (const notif of root.list) {
            if (notif.appName === appName)
                removed.push(notif);
            else
                kept.push(notif);
        }
        if (removed.length === 0)
            return;

        root.list = kept;
        for (const notif of removed)
            notif.disposeDetached();
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "clearNotifs"
        description: "Clear all notifications"
        onPressed: root.clearAll()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "toggleDnd"
        description: "Toggle do not disturb"
        onPressed: {
            props.dnd = !props.dnd;
        }
    }

    IpcHandler {
        function clear(): void {
            root.clearAll();
        }

        function isDndEnabled(): bool {
            return props.dnd;
        }

        function toggleDnd(): void {
            props.dnd = !props.dnd;
        }

        function enableDnd(): void {
            props.dnd = true;
        }

        function disableDnd(): void {
            props.dnd = false;
        }

        target: "notifs"
    }

    Component {
        id: notifComp

        NotifData {}
    }
}
